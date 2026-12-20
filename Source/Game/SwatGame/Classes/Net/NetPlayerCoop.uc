///////////////////////////////////////////////////////////////////////////////

class NetPlayerCoop extends NetPlayer;

var() HandheldEquipment NextReplicatedEquipmentGiven;
var() HandheldEquipment LastEquipmentGiven;

// Preserved remaining loadout state when this officer is revived with a First Aid Kit
var private bool bHasRevivedLoadoutState;
var private bool bAppliedRevivedLoadoutState;
var private int RevivedPriClip;
var private int RevivedPriAmmo[10];
var private int RevivedSecClip;
var private int RevivedSecAmmo[10];
var private int RevivedEquipCount[6];
var private int RevivedEquipRounds0[6];
var private int RevivedEquipRounds1[6];
var private int RevivedLightstickCount;
var private int RevivedGivenCounts[6];
var private int RevivedGivenPepperRounds0;
var private int RevivedGivenPepperRounds1;

replication
{
	// Things the server should send to the client
    reliable if ( bNetOwner && bNetDirty && (Role == ROLE_Authority) )
		NextReplicatedEquipmentGiven,
		bHasRevivedLoadoutState,
		RevivedPriClip, RevivedPriAmmo,
		RevivedSecClip, RevivedSecAmmo,
		RevivedEquipCount, RevivedEquipRounds0, RevivedEquipRounds1,
		RevivedLightstickCount, RevivedGivenCounts,
		RevivedGivenPepperRounds0, RevivedGivenPepperRounds1;
}


simulated function PostBeginPlay()
{
	Super.PostBeginPlay();

	log("NetPlayerCoop PostBeginPlay()");

	if ( Level.IsPlayingCOOP )
		bAlwaysRelevant = true;

	if(Role < ROLE_Authority)
	{
		log("Enabling tick for NetPlayerCoop");
		Enable('Tick');
	}
}

function OnTick()
{
	if(Role < ROLE_Authority)
	{
		log("NetPlayerCoop tick: NextReplicatedEquipmentGiven = " $ NextReplicatedEquipmentGiven $ ", LastEquipmentGiven = " $ LastEquipmentGiven);
		if(NextReplicatedEquipmentGiven != LastEquipmentGiven)
		{
			log("Replicated equipment given: " $ NextReplicatedEquipmentGiven);
			// we got replicated to us that we received a piece of equipment, so actually give it to us

			Loadout.GivenEquipmentFromPawn(NextReplicatedEquipmentGiven);
			SwatGamePlayerController(controller).theLoadOut.GivenEquipmentFromPawn(NextReplicatedEquipmentGiven);
			LastEquipmentGiven = NextReplicatedEquipmentGiven;
		}
	}
}

simulated function string GetViewportType()
{
	if (TeamNumber == 0)
		return "TeamA";
	else
		return "TeamB";
}

function SetSkins(TeamInfo NewTeam)
{
	if (NetTeam(NewTeam).GetTeamNumber() == 2)
	{
		Skins[2] = Material(DynamicLoadObject("mp_OfficerTex.NameTagRedShader", class'Material'));
		ReplicatedSkins[2] = Material(DynamicLoadObject("mp_OfficerTex.NameTagRedShader", class'Material'));
	}
	else
	{
		Skins[2] = Material(DynamicLoadObject("mp_OfficerTex.NameTagBlueShader", class'Material'));
		ReplicatedSkins[2] = Material(DynamicLoadObject("mp_OfficerTex.NameTagBlueShader", class'Material'));
	}

	ReplicatedSkins[0] = Skins[0];
	ReplicatedSkins[1] = Skins[1];
	ReplicatedSkins[3] = Skins[3];
}

simulated function SetPlayerSkins( OfficerLoadOut inLoadOut )
{
	if (ReplicatedCustomSkinClassName != "SwatGame.DefaultCustomSkin")
		Super.SetPlayerSkins( inLoadOut );
}

function OnTeamChanging(TeamInfo NewTeam)
{
	TeamNumber = NetTeam(NewTeam).GetTeamNumber();
	SetSkins(NewTeam);
}

simulated function int GetTeamNumber()
{
	if (NetTeam(PlayerReplicationInfo.Team) != None)
		return NetTeam(PlayerReplicationInfo.Team).GetTeamNumber();
	else
		return 0;
}

simulated function OnGivenNewEquipment(HandheldEquipment Equipment)
{
	if(Role < ROLE_Authority)
	{
		log("OnGivenNewEquipment called from client with Equipment = " $ Equipment);
	}
	else 
	{
		log("OnGivenNewEquipment called from server with Equipment = " $ Equipment);
	}
	NextReplicatedEquipmentGiven = Equipment;
}

// Captures whatever ammo and tactical aids OldOfficer had left when downed, and applies them to this revived officer
function CopyRemainingLoadoutFrom(SwatPlayer OldOfficer)
{
	local OfficerLoadOut OldLO;
	local FiredWeapon FW;
	local HandheldEquipment Item;
	local int i;

	if (Level.NetMode == NM_Client || OldOfficer == None)
	{
		return;
	}

	OldLO = OldOfficer.GetLoadOut();
	if (OldLO == None)
	{
		return;
	}

	RevivedPriClip = -1;
	RevivedSecClip = -1;
	for (i = 0; i < 10; ++i)
	{
		RevivedPriAmmo[i] = -1;
		RevivedSecAmmo[i] = -1;
	}

	FW = FiredWeapon(OldLO.GetItemAtPocket(Pocket.Pocket_PrimaryWeapon));
	if (FW != None && FW.Ammo != None)
	{
		RevivedPriClip = FW.Ammo.GetCurrentClip();
		for (i = 0; i < 10; ++i)
		{
			RevivedPriAmmo[i] = FW.Ammo.GetClip(i);
		}
	}

	FW = FiredWeapon(OldLO.GetItemAtPocket(Pocket.Pocket_SecondaryWeapon));
	if (FW != None && FW.Ammo != None)
	{
		RevivedSecClip = FW.Ammo.GetCurrentClip();
		for (i = 0; i < 10; ++i)
		{
			RevivedSecAmmo[i] = FW.Ammo.GetClip(i);
		}
	}

	for (i = 0; i < 6; ++i)
	{
		RevivedEquipCount[i] = 0;
		RevivedEquipRounds0[i] = -1;
		RevivedEquipRounds1[i] = -1;

		Item = HandheldEquipment(OldLO.GetItemAtPocket(Pocket(int(Pocket.Pocket_EquipOne) + i)));
		if (Item != None && Item.IsAvailable())
		{
			RevivedEquipCount[i] = Item.GetAvailableCount();
			FW = FiredWeapon(Item);
			if (FW != None && FW.Ammo != None)
			{
				RevivedEquipRounds0[i] = FW.Ammo.GetClip(0);
				RevivedEquipRounds1[i] = FW.Ammo.GetClip(1);
			}
		}
	}

	RevivedLightstickCount = 0;
	Item = HandheldEquipment(OldLO.GetItemAtPocket(Pocket.Pocket_Lightstick));
	if (Item != None && Item.IsAvailable())
	{
		RevivedLightstickCount = Item.GetAvailableCount();
	}

	for (i = 0; i < 6; ++i)
	{
		RevivedGivenCounts[i] = 0;
	}
	RevivedGivenPepperRounds0 = -1;
	RevivedGivenPepperRounds1 = -1;

	if (OldOfficer.GivenFlashbangs != None && OldOfficer.GivenFlashbangs.IsAvailable())
		RevivedGivenCounts[0] = OldOfficer.GivenFlashbangs.GetAvailableCount();
	if (OldOfficer.GivenGas != None && OldOfficer.GivenGas.IsAvailable())
		RevivedGivenCounts[1] = OldOfficer.GivenGas.GetAvailableCount();
	if (OldOfficer.GivenStinger != None && OldOfficer.GivenStinger.IsAvailable())
		RevivedGivenCounts[2] = OldOfficer.GivenStinger.GetAvailableCount();
	if (OldOfficer.GivenC2 != None && OldOfficer.GivenC2.IsAvailable())
		RevivedGivenCounts[3] = OldOfficer.GivenC2.GetAvailableCount();
	if (OldOfficer.GivenWedge != None && OldOfficer.GivenWedge.IsAvailable())
		RevivedGivenCounts[4] = OldOfficer.GivenWedge.GetAvailableCount();
	if (OldOfficer.GivenPepperSpray != None && OldOfficer.GivenPepperSpray.IsAvailable())
	{
		RevivedGivenCounts[5] = OldOfficer.GivenPepperSpray.GetAvailableCount();
		FW = FiredWeapon(OldOfficer.GivenPepperSpray);
		if (FW != None && FW.Ammo != None)
		{
			RevivedGivenPepperRounds0 = FW.Ammo.GetClip(0);
			RevivedGivenPepperRounds1 = FW.Ammo.GetClip(1);
		}
	}

	bHasRevivedLoadoutState = true;
	ApplyRevivedLoadoutState();
}

simulated function ApplyRevivedLoadoutState()
{
	local OfficerLoadOut CurLO;
	local FiredWeapon FW;
	local HandheldEquipment Item;
	local SwatGamePlayerController LPC;
	local int i;

	if (!bHasRevivedLoadoutState || bAppliedRevivedLoadoutState)
	{
		return;
	}

	CurLO = GetLoadOut();
	if (CurLO == None)
	{
		return;
	}

	bAppliedRevivedLoadoutState = true;

	FW = FiredWeapon(CurLO.GetItemAtPocket(Pocket.Pocket_PrimaryWeapon));
	if (FW != None && FW.Ammo != None)
	{
		if (RevivedPriClip >= 0)
		{
			FW.Ammo.SetCurrentClip(RevivedPriClip);
		}
		for (i = 0; i < 10; ++i)
		{
			FW.Ammo.SetClip(i, RevivedPriAmmo[i]);
		}
	}

	FW = FiredWeapon(CurLO.GetItemAtPocket(Pocket.Pocket_SecondaryWeapon));
	if (FW != None && FW.Ammo != None)
	{
		if (RevivedSecClip >= 0)
		{
			FW.Ammo.SetCurrentClip(RevivedSecClip);
		}
		for (i = 0; i < 10; ++i)
		{
			FW.Ammo.SetClip(i, RevivedSecAmmo[i]);
		}
	}

	for (i = 0; i < 6; ++i)
	{
		Item = HandheldEquipment(CurLO.GetItemAtPocket(Pocket(int(Pocket.Pocket_EquipOne) + i)));
		if (Item != None)
		{
			Item.SetAvailableCount(RevivedEquipCount[i], true);
			FW = FiredWeapon(Item);
			if (FW != None && FW.Ammo != None && RevivedEquipRounds0[i] >= 0)
			{
				FW.Ammo.SetClip(0, RevivedEquipRounds0[i]);
				if (RevivedEquipRounds1[i] >= 0)
				{
					FW.Ammo.SetClip(1, RevivedEquipRounds1[i]);
				}
			}
		}
	}

	Item = HandheldEquipment(CurLO.GetItemAtPocket(Pocket.Pocket_Lightstick));
	if (Item != None)
	{
		Item.SetAvailableCount(RevivedLightstickCount, true);
	}

	if (GivenFlashbangs != None)
		GivenFlashbangs.SetAvailableCount(RevivedGivenCounts[0], true);
	if (GivenGas != None)
		GivenGas.SetAvailableCount(RevivedGivenCounts[1], true);
	if (GivenStinger != None)
		GivenStinger.SetAvailableCount(RevivedGivenCounts[2], true);
	if (GivenC2 != None)
		GivenC2.SetAvailableCount(RevivedGivenCounts[3], true);
	if (GivenWedge != None)
		GivenWedge.SetAvailableCount(RevivedGivenCounts[4], true);
	if (GivenPepperSpray != None)
	{
		GivenPepperSpray.SetAvailableCount(RevivedGivenCounts[5], true);
		FW = FiredWeapon(GivenPepperSpray);
		if (FW != None && FW.Ammo != None && RevivedGivenPepperRounds0 >= 0)
		{
			FW.Ammo.SetClip(0, RevivedGivenPepperRounds0);
			if (RevivedGivenPepperRounds1 >= 0)
			{
				FW.Ammo.SetClip(1, RevivedGivenPepperRounds1);
			}
		}
	}

	if (Level.NetMode != NM_Client)
	{
		UpdateAmmoInfo();
	}

	LPC = SwatGamePlayerController(Level.GetLocalPlayerController());
	if (LPC != None && Controller == LPC)
	{
		Item = GetActiveItem();
		if (Item != None)
		{
			FW = FiredWeapon(Item);
			if (FW != None && FW.Ammo != None)
			{
				FW.Ammo.UpdateHUD();
			}
			else
			{
				Item.UpdateHUD();
			}
		}
		if (LPC.HasHUDPage())
		{
			LPC.GetHUDPage().UpdateWeight();
		}
	}
}

simulated function OnPostReplicationComplete()
{
	Super.OnPostReplicationComplete();
	ApplyRevivedLoadoutState();
}

simulated event PostNetReceive()
{
	Super.PostNetReceive();
	if (bHasRevivedLoadoutState && !bAppliedRevivedLoadoutState)
	{
		ApplyRevivedLoadoutState();
	}
}

state Dying
{
	simulated function BeginState()
	{
		Super.BeginState();
		if (Level.IsPlayingCOOP)
		{
			LifeSpan = 0.0;
		}
	}
}

defaultproperties
{
    Skins[0] = Material'mp_OfficerTex.mpSWAT_BDU_CamoShader'
    Skins[1] = Material'mp_OfficerTex.mpSWATelementLeadShader'
    Skins[2] = Material'mp_OfficerTex.NameTagRedShader'
    Skins[3] = Material'mp_OfficerTex.mpSWAT_vest_defaultShader'
	bReplicateSkins=true
}
