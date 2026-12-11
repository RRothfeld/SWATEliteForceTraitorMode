class FirstAidKit_ThirdPerson extends Engine.QualifiedUseEquipmentModel
	config(SwatEquipment);

// Optional custom Material override (e.g. "FirstAidKitTex.FirstAidKit_TP") configured in SwatEquipment.ini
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
	HolderBeginQualifyAnimation=ToolkitUseStart
	HolderQualifyLoopAnimation=ToolkitUseLoop
	HolderEndQualifyAnimation=ToolkitUseEnd
	HolderAnimationBlending=kAPT_Additive
	HolderShouldHideBeginAndEndAnims=true
	HolderEquipAnimation=EquipPepperSpray
	HolderUnequipAnimation=UnequipPepperSpray
	HolderMeleeAnimation=Melee_Spray
	EquippedSocket=GripRHand
	DrawType=DT_StaticMesh
	StaticMesh=StaticMesh'SwatGear_sm.PepperSpray'
}
