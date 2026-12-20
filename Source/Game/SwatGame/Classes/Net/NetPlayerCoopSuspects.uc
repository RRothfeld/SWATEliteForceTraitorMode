///////////////////////////////////////////////////////////////////////////////

class NetPlayerCoopSuspects extends NetPlayer;

var Mesh SuspectMesh;
var bool bSuspectIsFemale;
var name SuspectCharacterType;
var bool bSuspectIncapacitated;
var bool bSuspectArrested;
var float SuspectIncapacitatedHealthAmount;
var int SuspectPrimaryAmmoCount;
var int SuspectSecondaryAmmoCount;

var class<Equipment> SuspectCosmetic1Class;
var class<Equipment> SuspectCosmetic2Class;
var class<Equipment> SuspectCosmetic3Class;
var class<Equipment> SuspectCosmetic4Class;

// Client/server local cosmetic attachment references
var private array<Equipment> SpawnedSuspectCosmetics;
var private bool bSuspectCosmeticsSpawned;
var private bool bSuspectClientRagdolled;

// Server-only reference to the parked AI suspect this player took over
var private SwatEnemy LinkedEnemy;
var private bool bLinkedEnemyNeutralized;
var private bool bPlayerFiredWeapon;
var private string ControllingPlayerName;
var private SuspectInertController InertController;

replication
{
	reliable if (bNetDirty && Role == ROLE_Authority)
		SuspectMesh, bSuspectIsFemale, SuspectCharacterType,
		bSuspectIncapacitated, bSuspectArrested,
		SuspectPrimaryAmmoCount, SuspectSecondaryAmmoCount,
		SuspectCosmetic1Class, SuspectCosmetic2Class,
		SuspectCosmetic3Class, SuspectCosmetic4Class;
}

simulated event PostBeginPlay()
{
	Super.PostBeginPlay();

	if (Level.IsPlayingCOOP)
	{
		bAlwaysRelevant = true;
	}

	if (Role < ROLE_Authority)
	{
		Enable('Tick');
	}
}

simulated event PostNetBeginPlay()
{
	Super.PostNetBeginPlay();

	ApplySuspectAppearance();
}

simulated event Tick(float dTime)
{
	Super.Tick(dTime);

	if (Role < ROLE_Authority)
	{
		if (SuspectMesh != None && Mesh != SuspectMesh)
		{
			ApplySuspectAppearance();
		}
		else if (!bSuspectCosmeticsSpawned && HasAnySuspectCosmeticClass())
		{
			SpawnSuspectCosmetics();
		}

		if (bSuspectIncapacitated && !bSuspectClientRagdolled)
		{
			bSuspectClientRagdolled = true;
			HideActiveWeaponThirdPersonModel();
			BecomeRagdoll();
		}
	}
}

private function CleanupInertController()
{
	if (InertController != None)
	{
		if (Controller == InertController)
		{
			Controller = None;
		}
		if (InertController.Pawn == self)
		{
			InertController.Pawn = None;
		}
		InertController.Destroy();
		InertController = None;
	}
}

function Unpossessed()
{
	Super.Unpossessed();

	// Engine.dll PawnCollisionHandler::IsCollisionRisk dereferences OtherPawn->Controller
	// without a null check for any Pawn with bCollideActors && !bDeleteMe && Health > 0.
	// Attach an inert Controller so arrested/incapacitated suspect proxies never crash
	// nearby AI pawns running UpdateCollisionAvoidance.
	if (Level.NetMode != NM_Client && !bDeleteMe && bCollideActors && Health > 0 && Controller == None)
	{
		if (InertController == None)
		{
			InertController = Spawn(class'SwatGame.SuspectInertController');
		}
		if (InertController != None)
		{
			InertController.Destination = Location;
			InertController.Pawn = self;
			Controller = InertController;
		}
	}
}

simulated event Destroyed()
{
	if (Level.NetMode != NM_Client)
	{
		CleanupInertController();
	}
	DestroySuspectCosmetics();
	Super.Destroyed();
}

simulated function int GetTeamNumber()
{
	return 1;
}

simulated function bool IsFemale()
{
	return bSuspectIsFemale;
}

simulated function string GetViewportType()
{
	// Suspects never appear in officers' helmet camera viewports
	return "";
}

simulated function SwatEnemy GetLinkedEnemy()
{
	return LinkedEnemy;
}

///////////////////////////////////////////////////////////////////////////////
// Appearance & Cosmetics

private simulated function bool HasAnySuspectCosmeticClass()
{
	return (SuspectCosmetic1Class != None
		|| SuspectCosmetic2Class != None
		|| SuspectCosmetic3Class != None
		|| SuspectCosmetic4Class != None);
}

private simulated function DestroySuspectCosmetics()
{
	local int i;

	for (i = 0; i < SpawnedSuspectCosmetics.Length; ++i)
	{
		if (SpawnedSuspectCosmetics[i] != None)
		{
			SpawnedSuspectCosmetics[i].Destroy();
		}
	}
	SpawnedSuspectCosmetics.Remove(0, SpawnedSuspectCosmetics.Length);
	bSuspectCosmeticsSpawned = false;
}

private simulated function SpawnSingleSuspectCosmetic(class<Equipment> EqClass)
{
	local Equipment Eq;

	if (EqClass == None)
	{
		return;
	}

	Eq = Spawn(EqClass, self);
	if (Eq != None)
	{
		Eq.OnGivenToOwner();
		SpawnedSuspectCosmetics[SpawnedSuspectCosmetics.Length] = Eq;
	}
}

private simulated function SpawnSuspectCosmetics()
{
	if (bSuspectCosmeticsSpawned)
	{
		return;
	}

	bSuspectCosmeticsSpawned = true;
	SpawnSingleSuspectCosmetic(SuspectCosmetic1Class);
	SpawnSingleSuspectCosmetic(SuspectCosmetic2Class);
	SpawnSingleSuspectCosmetic(SuspectCosmetic3Class);
	SpawnSingleSuspectCosmetic(SuspectCosmetic4Class);
}

simulated function ApplySuspectSkins()
{
	local int i;

	for (i = 0; i < 4; ++i)
	{
		if (ReplicatedSkins[i] != None)
		{
			Skins[i] = ReplicatedSkins[i];
		}
	}
}

simulated function ApplySuspectAppearance()
{
	if (SuspectMesh != None && Mesh != SuspectMesh)
	{
		SwitchToMesh(SuspectMesh);
	}

	ApplySuspectSkins();

	if (HasAnySuspectCosmeticClass())
	{
		SpawnSuspectCosmetics();
	}
}

simulated function SetPlayerSkins(OfficerLoadOut inLoadOut)
{
	// Preserve the selected suspect's 3P skins instead of overwriting with SWAT officer BDU textures
	ApplySuspectSkins();
}

simulated function name GetLoadOutConfigName()
{
	return 'CoopSuspectLoadOut';
}

simulated function OnBeforeClientLoadoutInit(DynamicLoadOutSpec Spec)
{
	local int PrimaryCount, SecondaryCount;

	if (Spec == None)
	{
		return;
	}

	PrimaryCount = SuspectPrimaryAmmoCount;
	if (PrimaryCount <= 0)
	{
		PrimaryCount = ComputeSuspectAmmoCount(class<Ammunition>(Spec.LoadOutSpec[Pocket.Pocket_PrimaryAmmo]), false);
	}

	SecondaryCount = SuspectSecondaryAmmoCount;
	if (SecondaryCount <= 0)
	{
		SecondaryCount = ComputeSuspectAmmoCount(class<Ammunition>(Spec.LoadOutSpec[Pocket.Pocket_SecondaryAmmo]), true);
	}

	Spec.SetPrimaryAmmoCount(PrimaryCount);
	Spec.SetSecondaryAmmoCount(SecondaryCount);
}

simulated function OnPostReplicationComplete()
{
	ApplySuspectAppearance();
}

simulated function bool ShouldAllowForcedLoadoutOverride()
{
	return false;
}

// Plays a random voice line typical of this specific suspect when the player presses the Shout/Compliance key
function TriggerSuspectVoiceShout()
{
	local array<name> Candidates;
	local array<name> ValidEvents;
	local name ChosenEvent;
	local int i;

	if (Level.NetMode == NM_Client || LinkedEnemy == None || bSuspectIncapacitated || IsArrested() || Health <= 0)
	{
		return;
	}

	Candidates[Candidates.Length] = 'AnnouncedSpottedOfficer';
	Candidates[Candidates.Length] = 'AnnouncedNonCompliant';
	Candidates[Candidates.Length] = 'CalledForHelp';
	Candidates[Candidates.Length] = 'AnnouncedSpottedOfficerSurprised';
	Candidates[Candidates.Length] = 'AnnouncedSpottedOfficerScared';
	Candidates[Candidates.Length] = 'AnnouncedFlee';
	Candidates[Candidates.Length] = 'AnnouncedBarricade';
	Candidates[Candidates.Length] = 'AnnouncedInvestigate';
	Candidates[Candidates.Length] = 'ShotAtBreachedDoor';

	for (i = 0; i < Candidates.Length; ++i)
	{
		if (LinkedEnemy.TriggerEffectEvent(Candidates[i], , , , , , true))
		{
			ValidEvents[ValidEvents.Length] = Candidates[i];
		}
	}

	if (ValidEvents.Length > 0)
	{
		ChosenEvent = ValidEvents[Rand(ValidEvents.Length)];
	}
	else
	{
		ChosenEvent = 'AnnouncedNonCompliant';
	}

	// Move hidden LinkedEnemy to our location and play the SwatEnemy-matched effect on self (3D audio for all clients)
	LinkedEnemy.bCollideWorld = false;
	LinkedEnemy.SetLocation(Location);
	LinkedEnemy.AITriggerEffectEvent(ChosenEvent, self, , , , true, LinkedEnemy.Tag, false, Rand(10000));
}

function OnTeamChanging(TeamInfo NewTeam)
{
	TeamNumber = 1;
}

///////////////////////////////////////////////////////////////////////////////
// Animation Sets (standard human movement speeds; weight modifier gives natural lightness without armor)

simulated function EAnimationSet GetStandingWalkAnimSet()
{
	return kAnimationSetStealthStanding;
}

simulated function EAnimationSet GetStandingRunAnimSet()
{
	return kAnimationSetDynamicStanding;
}

simulated function EAnimationSet GetCrouchingAnimSet()
{
	return kAnimationSetCrouching;
}

simulated function EAnimationSet GetMachineGunAimPoseSet()
{
	if (SuspectCharacterType == 'EnemyMaleGang')
	{
		return kAnimationSetGangMachinegun;
	}
	return kAnimationSetMachineGun;
}

simulated function EAnimationSet GetHandGunAimPoseSet()
{
	if (SuspectCharacterType == 'EnemyMaleGang')
	{
		return kAnimationSetGangHandGun;
	}
	return kAnimationSetHandGun;
}

simulated function EAnimationSet GetUMPAimPoseSet()
{
	return GetSubMachineGunAimPoseSet();
}

simulated function EAnimationSet GetUMPLowReadyAimPoseSet()
{
	return GetSubMachineGunLowReadyAimPoseSet();
}

///////////////////////////////////////////////////////////////////////////////
// Server-side Initialization from Source SwatEnemy

private function class<FiredWeapon> LoadWeaponClass(string ClassPath)
{
	return class<FiredWeapon>(DynamicLoadObject(ClassPath, class'Class'));
}

private function class<Ammunition> LoadAmmoClass(string ClassPath)
{
	return class<Ammunition>(DynamicLoadObject(ClassPath, class'Class'));
}

// Resolve a suspect weapon class to a first-person-capable weapon class of the same general type
function class<FiredWeapon> ResolveFirstPersonWeaponClass(class<FiredWeapon> OrigClass, bool bIsSecondary)
{
	local name WName;
	local class BaseClass;

	if (OrigClass == None)
	{
		return None;
	}

	WName = OrigClass.Name;

	// Explicit mapping for BadguyWeapons (lack first-person models or have ShouldHaveFirstPersonModel=false)
	switch (WName)
	{
		case 'AK74suMG':
			return LoadWeaponClass("SwatEquipment.AK74sutMG");
		case 'AK74MG':
			return LoadWeaponClass("SwatEquipment.AK47MG");
		case 'BadguyColtM1911HG':
			return LoadWeaponClass("SwatEquipment.ColtM1911HG");
		case 'BadguyM4Super90SG':
			return LoadWeaponClass("SwatEquipment.M4Super90SG");
		case 'BadguyMP5SMG':
			return LoadWeaponClass("SwatEquipment.MP5SMG");
		case 'BadguySilencedMP5SMG':
			return LoadWeaponClass("SwatEquipment.SilencedMP5SMG");
		case 'BadguySAWMG':
			return LoadWeaponClass("SwatEquipment.SAWMG");
		case 'BadguyG36kMG':
			return LoadWeaponClass("SwatEquipment.G36kMG");
		case 'BadguyUMP45SMG':
			return LoadWeaponClass("SwatEquipment.UMP45SMG");
		case 'BadguyM4A1MG':
		case 'M4MG':
			return LoadWeaponClass("SwatEquipment.M4A1MG");
		case 'HK53SMG':
			return LoadWeaponClass("SwatEquipment.HK33MG");
		case 'SR25MG':
			return LoadWeaponClass("SwatEquipment.ColtAccurizedRifle");
		case 'Pump1SG':
		case 'SawedOffSG':
			return LoadWeaponClass("SwatEquipment.Remington870SG");
		case 'Pump2RifleGripSG':
			return LoadWeaponClass("SwatEquipment.NovaPumpSG");
		case 'BerettaM9HG':
		case 'BerettaM9HG_LowAmmo':
			return LoadWeaponClass("SwatEquipment.P226HG");
		case 'USP40HG':
			return LoadWeaponClass("SwatEquipment.Glock9mmHG");
		case 'IngramHG':
			if (bIsSecondary)
				return LoadWeaponClass("SwatEquipment.TEC9HG");
			return LoadWeaponClass("SwatEquipment.MAC10SMG");
		case 'ScorpionHG':
			return LoadWeaponClass("SwatEquipment.TEC9HG");
	}

	// If the weapon already has a first-person model and wants one, keep it directly
	if (OrigClass.default.ShouldHaveFirstPersonModel && OrigClass.default.FirstPersonModelClass != None)
	{
		return OrigClass;
	}

	// Generic fallback by weapon archetype if any custom/unlisted weapon lacks a first-person model
	BaseClass = class(DynamicLoadObject("SwatEquipment.Shotgun", class'Class'));
	if (BaseClass != None && ClassIsChildOf(OrigClass, BaseClass))
	{
		return LoadWeaponClass("SwatEquipment.Remington870SG");
	}
	BaseClass = class(DynamicLoadObject("SwatEquipment.SubMachineGun", class'Class'));
	if (BaseClass != None && ClassIsChildOf(OrigClass, BaseClass))
	{
		return LoadWeaponClass("SwatEquipment.MP5SMG");
	}
	BaseClass = class(DynamicLoadObject("SwatEquipment.MachineGun", class'Class'));
	if (BaseClass != None && ClassIsChildOf(OrigClass, BaseClass))
	{
		return LoadWeaponClass("SwatEquipment.M4A1MG");
	}
	BaseClass = class(DynamicLoadObject("SwatEquipment.Handgun", class'Class'));
	if (BaseClass != None && ClassIsChildOf(OrigClass, BaseClass))
	{
		return LoadWeaponClass("SwatEquipment.P226HG");
	}

	return LoadWeaponClass("SwatEquipment.P226HG");
}

simulated function int ComputeSuspectAmmoCount(class<Ammunition> AmmoClass, bool bIsSecondary)
{
	local class RoundBasedClass;

	if (AmmoClass == None)
	{
		return 0;
	}

	// Shotguns use RoundBasedAmmo where StartingAmmoAmount is total shells (not magazine count)
	RoundBasedClass = class(DynamicLoadObject("SwatEquipment.RoundBasedAmmo", class'Class'));
	if (RoundBasedClass != None && ClassIsChildOf(AmmoClass, RoundBasedClass))
	{
		return 24;
	}

	// ClipBasedAmmo: StartingAmmoAmount is number of magazines
	if (bIsSecondary)
	{
		return 4;
	}
	return 5;
}

function class<Ammunition> ResolveAmmoClass(class<FiredWeapon> MappedWeaponClass, class<FiredWeapon> OrigWeaponClass, class<Ammunition> OrigAmmoClass)
{
	local int i;
	local string CandidateName;
	local class<Ammunition> Candidate;

	if (MappedWeaponClass == None)
	{
		return None;
	}

	// If weapon was NOT substituted and has standard (non-LowAmmo) ammo, preserve it
	if (MappedWeaponClass == OrigWeaponClass && OrigAmmoClass != None && InStr(Caps(string(OrigAmmoClass.Name)), "LOWAMMO") < 0)
	{
		return OrigAmmoClass;
	}

	// Prefer the weapon's primary combat EnemyUsesAmmo entry (skipping breaching & low-ammo variants)
	for (i = 0; i < MappedWeaponClass.default.EnemyUsesAmmo.Length; ++i)
	{
		CandidateName = MappedWeaponClass.default.EnemyUsesAmmo[i].AmmoClass;
		if (CandidateName != "" && InStr(Caps(CandidateName), "BREACHING") < 0 && InStr(Caps(CandidateName), "LOWAMMO") < 0)
		{
			Candidate = LoadAmmoClass(CandidateName);
			if (Candidate != None)
			{
				return Candidate;
			}
		}
	}

	// Otherwise pick the first non-breaching PlayerAmmoOption
	for (i = 0; i < MappedWeaponClass.default.PlayerAmmoOption.Length; ++i)
	{
		CandidateName = MappedWeaponClass.default.PlayerAmmoOption[i];
		if (CandidateName != "" && InStr(Caps(CandidateName), "BREACHING") < 0)
		{
			Candidate = LoadAmmoClass(CandidateName);
			if (Candidate != None)
			{
				return Candidate;
			}
		}
	}

	// Last resort: first PlayerAmmoOption
	if (MappedWeaponClass.default.PlayerAmmoOption.Length > 0)
	{
		return LoadAmmoClass(MappedWeaponClass.default.PlayerAmmoOption[0]);
	}

	return OrigAmmoClass;
}

private function ClassifySuspectEquipment(
	class<Equipment> EqClass,
	out class<Actor> OutBodyArmor,
	out class<Actor> OutHeadArmor,
	out array< class<Equipment> > OutCosmetics)
{
	local class<Actor> GasMaskClass;

	if (EqClass == None)
	{
		return;
	}

	// Skip held evidence and officer pouches/holsters
	if (ClassIsChildOf(EqClass, class'SwatGame.WieldableEvidenceEquipment'))
	{
		return;
	}

	if (ClassIsChildOf(EqClass, class'Engine.BodyArmor'))
	{
		OutBodyArmor = EqClass;
		return;
	}

	if (ClassIsChildOf(EqClass, class'Engine.Headgear') || ClassIsChildOf(EqClass, class'Engine.ProtectiveEquipment'))
	{
		// Gas masks with enemy-only classes still grant full gas mask protection + FP overlay
		if (InStr(Caps(string(EqClass.Name)), "GASMASK") >= 0)
		{
			GasMaskClass = class<Actor>(DynamicLoadObject("SwatProtectiveEquipment.GasMask", class'Class'));
			if (GasMaskClass != None)
			{
				OutHeadArmor = GasMaskClass;
				return;
			}
		}
		OutHeadArmor = EqClass;
		return;
	}

	// Cosmetic suspect headgear/glasses (SwatSimpleEquipment) - attach for authentic 3P look
	OutCosmetics[OutCosmetics.Length] = EqClass;
}

function ConfigureFromSourceEnemy(SwatEnemy SourceEnemy)
{
	local int i;
	local FiredWeapon SrcPrimary, SrcBackup;
	local class<FiredWeapon> PrimaryClass, BackupClass;
	local class<Ammunition> PrimaryAmmoClass, BackupAmmoClass;
	local class<Actor> BodyArmorClass, HeadArmorClass;
	local array< class<Equipment> > Cosmetics;
	local OfficerLoadOut SuspectLoadOut;
	local DynamicLoadOutSpec Spec;

	assert(Level.NetMode != NM_Client);
	assert(SourceEnemy != None);

	LinkedEnemy = SourceEnemy;
	bLinkedEnemyNeutralized = false;
	bSuspectIncapacitated = false;
	bSuspectArrested = false;
	if (Controller != None && Controller.PlayerReplicationInfo != None)
	{
		ControllingPlayerName = Controller.PlayerReplicationInfo.PlayerName;
	}
	else
	{
		ControllingPlayerName = GetHumanReadableName();
	}

	// Retain the suspect's health and incapacitation properties
	Health = Max(1, SourceEnemy.Health);
	SuspectIncapacitatedHealthAmount = SourceEnemy.GetIncapacitatedDamageAmount();
	if (SuspectIncapacitatedHealthAmount <= 0.0)
	{
		SuspectIncapacitatedHealthAmount = 30.0;
	}

	// Copy 3P mesh, skins, gender, character type, and voice tag
	SuspectMesh = SourceEnemy.Mesh;
	bSuspectIsFemale = SourceEnemy.IsFemale();
	if (SourceEnemy.Instance != None)
	{
		SuspectCharacterType = SourceEnemy.Instance.CharacterType;
	}
	if (SourceEnemy.GetVoiceType() != '')
	{
		Tag = SourceEnemy.GetVoiceType();
	}

	for (i = 0; i < 4; ++i)
	{
		Skins[i] = SourceEnemy.Skins[i];
		ReplicatedSkins[i] = SourceEnemy.Skins[i];
	}

	// Inspect suspect's archetype equipment for armor, gas mask/helmet, and cosmetic attachments
	if (SourceEnemy.Instance != None)
	{
		ClassifySuspectEquipment(SourceEnemy.Instance.SelectedEquipment1Class, BodyArmorClass, HeadArmorClass, Cosmetics);
		ClassifySuspectEquipment(SourceEnemy.Instance.SelectedEquipment2Class, BodyArmorClass, HeadArmorClass, Cosmetics);
		ClassifySuspectEquipment(SourceEnemy.Instance.SelectedEquipment3Class, BodyArmorClass, HeadArmorClass, Cosmetics);
		ClassifySuspectEquipment(SourceEnemy.Instance.SelectedEquipment4Class, BodyArmorClass, HeadArmorClass, Cosmetics);
	}

	// Fallback armor/gas mask detection from active SkeletalRegionProtection if Instance lacked them
	if (BodyArmorClass == None && SourceEnemy.GetSkeletalRegionProtection(REGION_Torso) != None)
	{
		BodyArmorClass = SourceEnemy.GetSkeletalRegionProtection(REGION_Torso).Class;
	}
	if (HeadArmorClass == None && SourceEnemy.HasProtection('IProtectFromCSGas'))
	{
		HeadArmorClass = class<Actor>(DynamicLoadObject("SwatProtectiveEquipment.GasMask", class'Class'));
	}
	else if (HeadArmorClass == None && SourceEnemy.GetSkeletalRegionProtection(REGION_Head) != None)
	{
		HeadArmorClass = SourceEnemy.GetSkeletalRegionProtection(REGION_Head).Class;
	}

	if (Cosmetics.Length > 0) SuspectCosmetic1Class = Cosmetics[0];
	if (Cosmetics.Length > 1) SuspectCosmetic2Class = Cosmetics[1];
	if (Cosmetics.Length > 2) SuspectCosmetic3Class = Cosmetics[2];
	if (Cosmetics.Length > 3) SuspectCosmetic4Class = Cosmetics[3];

	// Extract and map suspect's weapons (primary and backup only)
	SrcPrimary = SourceEnemy.GetPrimaryWeapon();
	SrcBackup = SourceEnemy.GetBackupWeapon();

	if (SrcPrimary != None && !SrcPrimary.IsA('NoWeapon'))
	{
		PrimaryClass = ResolveFirstPersonWeaponClass(SrcPrimary.Class, false);
		PrimaryAmmoClass = ResolveAmmoClass(PrimaryClass, SrcPrimary.Class, SrcPrimary.AmmoClass);
	}

	if (SrcBackup != None && !SrcBackup.IsA('NoWeapon'))
	{
		BackupClass = ResolveFirstPersonWeaponClass(SrcBackup.Class, true);
		BackupAmmoClass = ResolveAmmoClass(BackupClass, SrcBackup.Class, SrcBackup.AmmoClass);
	}

	// Build a strictly restricted suspect loadout (no officer gear, no toolkit, no wedges, no grenades)
	SuspectLoadOut = Spawn(class'EliteLoadout', self, 'CoopSuspectLoadOut');
	assert(SuspectLoadOut != None);

	for (i = 0; i < Pocket.EnumCount; ++i)
	{
		SetPocketItemClass(Pocket(i), None);
	}

	SetPocketItemClass(Pocket.Pocket_PrimaryWeapon, PrimaryClass);
	SetPocketItemClass(Pocket.Pocket_PrimaryAmmo, PrimaryAmmoClass);
	SetPocketItemClass(Pocket.Pocket_SecondaryWeapon, BackupClass);
	SetPocketItemClass(Pocket.Pocket_SecondaryAmmo, BackupAmmoClass);
	SetPocketItemClass(Pocket.Pocket_BodyArmor, BodyArmorClass);
	SetPocketItemClass(Pocket.Pocket_HeadArmor, HeadArmorClass);
	SetPocketItemClass(Pocket.Pocket_IAmCuffed, class<Actor>(DynamicLoadObject("SwatEquipment.IAmCuffed", class'Class')));

	SetCustomSkinClassName("SwatGame.DefaultCustomSkin");

	SuspectPrimaryAmmoCount = ComputeSuspectAmmoCount(PrimaryAmmoClass, false);
	SuspectSecondaryAmmoCount = ComputeSuspectAmmoCount(BackupAmmoClass, true);

	Spec = GetLoadoutSpec();
	Spec.SetPrimaryAmmoCount(SuspectPrimaryAmmoCount);
	Spec.SetSecondaryAmmoCount(SuspectSecondaryAmmoCount);

	SuspectLoadOut.Initialize(Spec, true);
	ReceiveLoadOut(SuspectLoadOut);

	// Re-apply suspect 3P mesh, skins, and cosmetics after loadout initialization
	ApplySuspectAppearance();
	InitializeReplicatedCounts();
}

simulated function DoDefaultEquip()
{
	local FiredWeapon PrimaryWep, BackupWep;
	local FiredWeapon WeaponToEquip;

	if (Level.NetMode == NM_Client)
	{
		return;
	}

	if (LoadOut == None)
	{
		return;
	}

	PrimaryWep = LoadOut.GetPrimaryWeapon();
	BackupWep = LoadOut.GetBackupWeapon();

	if (PrimaryWep != None && !PrimaryWep.IsA('NoWeapon'))
	{
		WeaponToEquip = PrimaryWep;
		if (BackupWep != None && !BackupWep.IsA('NoWeapon')
			&& PrimaryWep.Ammo != None && PrimaryWep.Ammo.IsEmpty()
			&& BackupWep.Ammo != None && !BackupWep.Ammo.IsEmpty())
		{
			WeaponToEquip = BackupWep;
		}
	}
	else if (BackupWep != None && !BackupWep.IsA('NoWeapon'))
	{
		WeaponToEquip = BackupWep;
	}

	if (WeaponToEquip != None)
	{
		AuthorizedEquipOnServer(WeaponToEquip.GetSlot());
	}
}

///////////////////////////////////////////////////////////////////////////////
// Death, Incapacitation, Restraint & Sync to Linked SwatEnemy

simulated function float GetIncapacitatedDamageAmount()
{
	return SuspectIncapacitatedHealthAmount;
}

simulated function bool IsIncapacitated()
{
	return bSuspectIncapacitated;
}

simulated function bool CanBeArrestedNow()
{
	if (bSuspectIncapacitated || IsArrested())
	{
		return false;
	}
	return Super.CanBeArrestedNow();
}

function string GetSuspectChatDisplayName()
{
	if (ControllingPlayerName != "")
	{
		return "Suspect (" $ ControllingPlayerName $ ")";
	}
	return "Suspect (" $ GetHumanReadableName() $ ")";
}

function ReactToC2Detonation(Actor C2Charge, float StunRadius, float AIStunDuration)
{
	local float DazeDuration;

	if (Level.NetMode == NM_Client || C2Charge == None || CantBeDazed() || bSuspectIncapacitated || IsArrested())
	{
		return;
	}

	if (VSize(Location - C2Charge.Location) <= StunRadius)
	{
		DazeDuration = FClamp(AIStunDuration, 4.0, 8.0);
		LastStingWeapon = StingGrenade;
		ApplyDazedEffect(DazeDuration, DazeDuration * 0.75, DazeDuration);
	}
}

private simulated function HideActiveWeaponThirdPersonModel()
{
	local HandheldEquipment ActiveEq, PriEq, SecEq;
	local HandheldEquipmentModel TPModel;

	ActiveEq = GetActiveItem();
	if (ActiveEq != None)
	{
		TPModel = ActiveEq.GetThirdPersonModel();
		if (TPModel != None)
		{
			TPModel.Hide();
		}
	}

	if (LoadOut != None)
	{
		PriEq = LoadOut.GetPrimaryWeapon();
		if (PriEq != None && PriEq != ActiveEq)
		{
			TPModel = PriEq.GetThirdPersonModel();
			if (TPModel != None)
			{
				TPModel.Hide();
			}
		}

		SecEq = LoadOut.GetBackupWeapon();
		if (SecEq != None && SecEq != ActiveEq)
		{
			TPModel = SecEq.GetThirdPersonModel();
			if (TPModel != None)
			{
				TPModel.Hide();
			}
		}
	}
}

private function SyncLinkedEnemyNeutralized(int Outcome, Pawn Instigator, class<DamageType> DamageType)
{
	if (Level.NetMode == NM_Client)
	{
		return;
	}

	if (SwatGameInfo(Level.Game) != None && LinkedEnemy != None)
	{
		SwatGameInfo(Level.Game).UnregisterControlledSuspect(LinkedEnemy);
	}

	if (LinkedEnemy != None && !bLinkedEnemyNeutralized)
	{
		bLinkedEnemyNeutralized = true;
		LinkedEnemy.ForceNeutralizedFromPlayerProxy(Outcome, Instigator, DamageType, Location);
	}
}

function BecomeSuspectIncapacitated(Pawn Incapacitator, class<DamageType> DamageType)
{
	local SwatGamePlayerController SGPC;

	if (Level.NetMode == NM_Client || bSuspectIncapacitated)
	{
		return;
	}

	Health = Max(1, Health);
	bSuspectIncapacitated = true;
	bSuspectClientRagdolled = true;

	SGPC = SwatGamePlayerController(Controller);

	HideActiveWeaponThirdPersonModel();
	UnTriggerAllNonLethalEffectEvents();
	DisableCollisionAvoidance();
	BecomeRagdoll();

	// Sync original AI suspect as incapacitated and drop its weapons as evidence
	SyncLinkedEnemyNeutralized(1, Incapacitator, DamageType);

	// Broadcast chat message reflecting that an officer incapacitated a player-controlled suspect
	if (SwatGameInfo(Level.Game) != None)
	{
		SwatGameInfo(Level.Game).BroadcastSuspectIncapacitated(Incapacitator, self, DamageType);
	}

	// Stop player control and start the respawn timer
	if (SGPC != None)
	{
		if (Incapacitator != None)
			SGPC.OnSuspectControlEnded(Incapacitator.Controller, true, false, false, false, self);
		else
			SGPC.OnSuspectControlEnded(None, true, false, false, false, self);
	}
}

simulated function PostTakeDamage(int Damage, Pawn instigatedBy, Vector hitlocation,
	Vector momentum, class<DamageType> damageType)
{
	Super.PostTakeDamage(Damage, instigatedBy, hitlocation, momentum, damageType);

	if (Level.NetMode != NM_Client && !bSuspectIncapacitated && !IsArrested() && ShouldBecomeIncapacitated())
	{
		BecomeSuspectIncapacitated(instigatedBy, damageType);
	}
}

simulated function PlayDying(class<DamageType> DamageType, vector HitLoc, vector HitMomentum, vector inKillerLocation)
{
	bSuspectIncapacitated = false;
	HideActiveWeaponThirdPersonModel();
	DisableCollisionAvoidance();
	Super.PlayDying(DamageType, HitLoc, HitMomentum, inKillerLocation);
}

simulated function Died(Controller Killer, class<DamageType> damageType, vector HitLocation, vector HitMomentum)
{
	local SwatGamePlayerController SGPC;
	local Pawn KillerPawn;

	if (Level.NetMode != NM_Client)
	{
		if (Killer != None)
		{
			KillerPawn = Killer.Pawn;
		}

		// If damage landed in the incapacitation band (not overkill) and not already incapacitated, incapacitate instead of killing
		if (!bSuspectIncapacitated && ShouldBecomeIncapacitated())
		{
			BecomeSuspectIncapacitated(KillerPawn, damageType);
			return;
		}

		SGPC = SwatGamePlayerController(Controller);

		// Detach inert collision-avoidance controller before Super.Died() runs (dead pawns have Health <= 0 so FindCollisionRisks skips them)
		CleanupInertController();

		// If finishing off an already-incapacitated suspect, update LinkedEnemy from incapacitated to dead
		if (bSuspectIncapacitated && LinkedEnemy != None)
		{
			bSuspectIncapacitated = false;
			LinkedEnemy.SetIncapacitated(false);
			LinkedEnemy.Health = 0;
			SwatGameInfo(Level.Game).GameEvents.PawnDied.Triggered(LinkedEnemy, KillerPawn, true, damageType);
			if (SGPC == None && SwatGameInfo(Level.Game) != None)
			{
				SwatGameInfo(Level.Game).BroadcastSuspectKilled(KillerPawn, self, damageType);
			}
		}
		else
		{
			bSuspectIncapacitated = false;
			SyncLinkedEnemyNeutralized(2, KillerPawn, damageType);
		}

		HideActiveWeaponThirdPersonModel();
		DisableCollisionAvoidance();
		Super.Died(Killer, damageType, HitLocation, HitMomentum);

		if (SGPC != None)
		{
			SGPC.OnSuspectControlEnded(Killer, false, false, false, false, self);
		}
	}
	else
	{
		bSuspectIncapacitated = false;
		HideActiveWeaponThirdPersonModel();
		DisableCollisionAvoidance();
		Super.Died(Killer, damageType, HitLocation, HitMomentum);
	}
}

simulated function OnArrestedSwatPawn(Pawn Arrester)
{
	local SwatGamePlayerController SGPC;

	bSuspectArrested = true;
	HideActiveWeaponThirdPersonModel();
	DisableCollisionAvoidance();

	Super.OnArrestedSwatPawn(Arrester);

	if (Level.NetMode != NM_Client)
	{
		SGPC = SwatGamePlayerController(Controller);

		SyncLinkedEnemyNeutralized(3, Arrester, None);

		// Keep the handcuffed suspect body kneeling in the world, stop player control, and start respawn delay
		SetForceCrouchState(true);
		if (SGPC != None)
		{
			if (Arrester != None)
				SGPC.OnSuspectControlEnded(Arrester.Controller, false, true, false, false, self);
			else
				SGPC.OnSuspectControlEnded(None, false, true, false, false, self);
		}
	}
}

function ServerBeginFiringWeapon(EquipmentSlot ItemSlot)
{
	bPlayerFiredWeapon = true;
	Super.ServerBeginFiringWeapon(ItemSlot);
}

// Called when the player voluntarily returns to suspect selection mid-life
function ReleaseControlToAI()
{
	RestoreLinkedEnemyOnDisconnect();
}

// Called when the player chooses to surrender: restores the AI suspect and forces immediate compliance
function SurrenderControlToAI()
{
	local vector RestoreLoc;

	if (Level.NetMode == NM_Client || LinkedEnemy == None || bLinkedEnemyNeutralized)
	{
		return;
	}

	if (SwatGameInfo(Level.Game) != None)
	{
		SwatGameInfo(Level.Game).UnregisterControlledSuspect(LinkedEnemy);
	}

	if (!bSuspectIncapacitated && !bSuspectArrested && Health > 0)
	{
		DisableCollisionAvoidance();
		SetCollision(false, false, false);
		bCollideWorld = false;

		RestoreLoc = Location;
		if (bIsCrouched)
		{
			RestoreLoc.Z += FMax(0.0, LinkedEnemy.default.CollisionHeight - CollisionHeight);
		}

		LinkedEnemy.RestoreAndSurrenderFromPlayerTakeover(RestoreLoc, Rotation, Health, ControllingPlayerName);
		LinkedEnemy = None;
	}
}

// Called when control is handed back to AI (voluntary switch or disconnect while alive & un-arrested)
function RestoreLinkedEnemyOnDisconnect()
{
	local vector RestoreLoc;
	local bool bAlertedByPlayer;

	if (Level.NetMode == NM_Client || LinkedEnemy == None || bLinkedEnemyNeutralized)
	{
		return;
	}

	if (SwatGameInfo(Level.Game) != None)
	{
		SwatGameInfo(Level.Game).UnregisterControlledSuspect(LinkedEnemy);
	}

	if (!bSuspectIncapacitated && !bSuspectArrested && Health > 0)
	{
		// Disable proxy collision first so LinkedEnemy.SetLocation() is never blocked by this pawn
		DisableCollisionAvoidance();
		SetCollision(false, false, false);
		bCollideWorld = false;

		RestoreLoc = Location;
		if (bIsCrouched)
		{
			RestoreLoc.Z += FMax(0.0, LinkedEnemy.default.CollisionHeight - CollisionHeight);
		}

		bAlertedByPlayer = bPlayerFiredWeapon || IsNonlethaled();

		LinkedEnemy.RestoreFromPlayerTakeover(RestoreLoc, Rotation, Health, bAlertedByPlayer);
		LinkedEnemy = None;
	}
}

///////////////////////////////////////////////////////////////////////////////
// TOC Reporting (officers report downed/incapacitated/arrested player suspects)

simulated function bool CanBeUsedNow()
{
	return Level.IsPlayingCOOP
		&& !HasBeenReportedToTOC()
		&& (bSuspectIncapacitated || IsArrested() || !class.static.checkConscious(self));
}

simulated function OnUsed(Pawn Other)
{
	// Fires ReportableReportedToTOC(self, Other) once; Procedure_ReportCharactersToTOC maps self -> LinkedEnemy
	Super.OnUsed(Other);

	if (Level.NetMode != NM_Client && LinkedEnemy != None && !LinkedEnemy.HasBeenReportedToTOC())
	{
		LinkedEnemy.PostUsed();
	}
}

simulated function name GetEffectEventForReportingToTOC()
{
	if (IsArrested())
	{
		return 'ReportedSuspectSecured';
	}
	else if (bSuspectIncapacitated)
	{
		return 'ReportedInjSuspectSecured';
	}
	return 'ReportedDeadSuspect';
}

simulated function name GetEffectEventForReportResponseFromTOC()
{
	if (bSuspectIncapacitated)
	{
		return 'RepliedInjSuspectReported';
	}
	return 'RepliedSuspectReported';
}

state Dying
{
	function BeginState()
	{
		Super.BeginState();
		LifeSpan = 0.0;
	}

	function Timer()
	{
		// Keep dead player-controlled suspect bodies in the world so officers can always report them to TOC
	}
}

defaultproperties
{
	TeamNumber=1
	SuspectIncapacitatedHealthAmount=30.0
	bReplicateSkins=true
}
