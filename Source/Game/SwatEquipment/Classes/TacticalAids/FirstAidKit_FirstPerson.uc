class FirstAidKit_FirstPerson extends Engine.QualifiedUseEquipmentModel
	config(SwatEquipment);

// Optional custom Material override (e.g. "FirstAidKitTex.FirstAidKit_FP") configured in SwatEquipment.ini
// so the First Aid Kit texture can be swapped independently of Pepper Spray.
var config string CustomSkinName;

simulated function PostBeginPlay()
{
	Super.PostBeginPlay();
	ApplyCustomSkin();
}

simulated function PostNetBeginPlay()
{
	Super.PostNetBeginPlay();
	ApplyCustomSkin();
}

simulated protected function ApplyCustomSkin()
{
	local Material SkinMat;

	if (CustomSkinName != "")
	{
		SkinMat = Material(DynamicLoadObject(CustomSkinName, class'Material', true));
		if (SkinMat != None)
		{
			Skins[0] = SkinMat;
		}
	}
}

defaultproperties
{
	EquipAnimation=Equip
	UnequipAnimation=UnEquip
	HolderIdleAnimations(0)=(Chance=100,Animation=PeppersprayIdle)
	HolderLowReadyIdleAnimation=PeppersprayLowReady
	HolderDisorientedLowReadyIdleAnimation=1911cantShoot
	HolderEquipAnimation=PeppersprayEquip
	HolderUnequipAnimation=PeppersprayUnequip
	HolderMeleeAnimation=PeppersprayMelee
	HolderBeginQualifyAnimation=PeppersprayFire
	HolderQualifyLoopAnimation=PeppersprayIdle
	EquippedSocket=PepperspraySocket
	Mesh=SkeletalMesh'FP_Pepperspray.FP_Pepperspray'
}
