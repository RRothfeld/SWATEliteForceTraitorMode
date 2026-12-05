// ====================================================================
//  Class:  SwatGui.SwatMPLoadoutPanel
//  Parent: SwatGUIPanel
//
//  Menu to load map from entry screen.
// ====================================================================

class SwatMPLoadoutPanel extends SwatLoadoutPanel
    ;

var array<class> ServerDisabledEquipment;
var array<class> ServerDisabledTraitorEquipment;

import enum EMPMode from Engine.Repo;

///////////////////////////
// Initialization & Page Delegates
///////////////////////////
function InitComponent(GUIComponent MyOwner)
{
	Super.InitComponent(MyOwner);
	SwatGuiController(Controller).SetMPLoadoutPanel(self);
}

private function ParseDisabledEquipmentList(string ClassListString, out array<class> TargetList)
{
	local array<string> SplitString;
	local class LoadedClass;
	local int i;

	TargetList.Length = 0;

	Split(ClassListString, ",", SplitString);
	for(i = 0; i < SplitString.Length; i++)
	{
		if(SplitString[i] == "")
		{
			continue;
		}
		LoadedClass = class<Equipment>(DynamicLoadObject(SplitString[i], class'Class'));
		if(LoadedClass != None)
		{
			TargetList[TargetList.Length] = LoadedClass;
		}
	}
}

function EvaluateServerDisabledEquipment()
{
	local ServerSettings Settings;
	local SwatGameReplicationInfo SGRI;

	SGRI = SwatGameReplicationInfo(PlayerOwner().GameReplicationInfo);
	if(SGRI != None && SGRI.HasSyncedDisabledEquipment())
	{
		ParseDisabledEquipmentList(SGRI.GetSyncedDisabledEquipment(), ServerDisabledEquipment);
		ParseDisabledEquipmentList(SGRI.GetSyncedDisabledTraitorEquipment(), ServerDisabledTraitorEquipment);
		return;
	}

	if(PlayerOwner().Level.NetMode == NM_Client)
	{
		ServerDisabledEquipment.Length = 0;
		ServerDisabledTraitorEquipment.Length = 0;
		return;
	}

	Settings = ServerSettings(PlayerOwner().Level.CurrentServerSettings);
	if(Settings == None)
	{
		ServerDisabledEquipment.Length = 0;
		ServerDisabledTraitorEquipment.Length = 0;
		return;
	}

	ParseDisabledEquipmentList(Settings.DisabledEquipment, ServerDisabledEquipment);
	ParseDisabledEquipmentList(Settings.DisabledTraitorEquipment, ServerDisabledTraitorEquipment);
}

function bool IsTraitorLoadout()
{
	if(MyCurrentLoadOut != None && MyCurrentLoadOut.LoadOutSpec[Pocket.Pocket_CustomSkin] != None)
	{
		return InStr(Caps(String(MyCurrentLoadOut.LoadOutSpec[Pocket.Pocket_CustomSkin])), "SUSPECT") != -1;
	}

	if(MyCurrentLoadOut != None && MyCurrentLoadOut.GetCustomSkinSpec() != "")
	{
		return InStr(Caps(MyCurrentLoadOut.GetCustomSkinSpec()), "SUSPECT") != -1;
	}

	return false;
}

private function bool IsServerDisabledForCurrentRole(class EquipmentClass)
{
	local int i;

	if(EquipmentClass == None)
	{
		return false;
	}

	if(IsTraitorLoadout())
	{
		for(i = 0; i < ServerDisabledTraitorEquipment.Length; i++)
		{
			if(EquipmentClass == ServerDisabledTraitorEquipment[i])
			{
				return true;
			}
		}
	}
	else
	{
		for(i = 0; i < ServerDisabledEquipment.Length; i++)
		{
			if(EquipmentClass == ServerDisabledEquipment[i])
			{
				return true;
			}
		}
	}

	return false;
}

private function class<actor> FindValidAmmoForWeapon(class<FiredWeapon> WeaponClass)
{
	local int i;
	local class<actor> AmmoClass;

	if(WeaponClass == None)
	{
		return MyCurrentLoadOut.GetSafeFallbackForPocket(Pocket_PrimaryAmmo);
	}

	for(i = 0; i < WeaponClass.default.PlayerAmmoOption.Length; i++)
	{
		AmmoClass = class<actor>(DynamicLoadObject(WeaponClass.default.PlayerAmmoOption[i], class'Class', true));
		if(AmmoClass != None && CheckValidity(AmmoClass, NETVALID_All))
		{
			return AmmoClass;
		}
	}

	return None;
}

private function bool SanitizeWeaponPair(Pocket WeaponPocket, Pocket AmmoPocket)
{
	local class<actor> CurrentItem;
	local class<actor> FallbackWeapon;
	local class<actor> FallbackAmmo;
	local bool bChanged;

	FallbackWeapon = class'LoadOutValidationBase'.static.GetSafeFallbackForPocket(WeaponPocket);
	FallbackAmmo = class'LoadOutValidationBase'.static.GetSafeFallbackForPocket(AmmoPocket);

	CurrentItem = MyCurrentLoadOut.LoadOutSpec[WeaponPocket];
	if(CurrentItem != None && (!CheckValidity(CurrentItem, NETVALID_All) || !CheckCampaignValid(CurrentItem)))
	{
		if(MyCurrentLoadOut.LoadOutSpec[WeaponPocket] != FallbackWeapon)
		{
			MyCurrentLoadOut.LoadOutSpec[WeaponPocket] = FallbackWeapon;
			bChanged = true;
		}
		if(MyCurrentLoadOut.LoadOutSpec[AmmoPocket] != FallbackAmmo)
		{
			MyCurrentLoadOut.LoadOutSpec[AmmoPocket] = FallbackAmmo;
			bChanged = true;
		}
		return bChanged;
	}

	// Weapon is valid; ensure its selected ammo is valid for both weapon and role
	CurrentItem = MyCurrentLoadOut.LoadOutSpec[AmmoPocket];
	if(CurrentItem == None || !CheckValidity(CurrentItem, NETVALID_All) || !MyCurrentLoadOut.ValidForLoadoutSpec(CurrentItem, AmmoPocket))
	{
		FallbackAmmo = FindValidAmmoForWeapon(class<FiredWeapon>(MyCurrentLoadOut.LoadOutSpec[WeaponPocket]));
		if(FallbackAmmo != None)
		{
			if(MyCurrentLoadOut.LoadOutSpec[AmmoPocket] != FallbackAmmo)
			{
				MyCurrentLoadOut.LoadOutSpec[AmmoPocket] = FallbackAmmo;
				bChanged = true;
			}
		}
		else
		{
			// All ammo options for this weapon are disabled; remove the weapon too
			MyCurrentLoadOut.LoadOutSpec[WeaponPocket] = FallbackWeapon;
			MyCurrentLoadOut.LoadOutSpec[AmmoPocket] = class'LoadOutValidationBase'.static.GetSafeFallbackForPocket(AmmoPocket);
			bChanged = true;
		}
	}

	return bChanged;
}

// Check all pockets against the active role (Officer or Traitor) and remove disabled items.
function bool SanitizeLoadOutForCurrentRole()
{
	local int i;
	local bool bChanged;
	local class<actor> CurrentItem;
	local class<actor> FallbackItem;

	if(MyCurrentLoadOut == None)
	{
		return false;
	}

	if(SanitizeWeaponPair(Pocket.Pocket_PrimaryWeapon, Pocket.Pocket_PrimaryAmmo))
	{
		bChanged = true;
	}
	if(SanitizeWeaponPair(Pocket.Pocket_SecondaryWeapon, Pocket.Pocket_SecondaryAmmo))
	{
		bChanged = true;
	}

	// Check remaining equipment and armor pockets
	for(i = Pocket.Pocket_EquipOne; i <= Pocket.Pocket_Toolkit; i++)
	{
		CurrentItem = MyCurrentLoadOut.LoadOutSpec[i];
		if(CurrentItem != None && (!CheckValidity(CurrentItem, NETVALID_All) || !CheckCampaignValid(CurrentItem) || !MyCurrentLoadOut.ValidForLoadoutSpec(CurrentItem, Pocket(i))))
		{
			FallbackItem = class'LoadOutValidationBase'.static.GetSafeFallbackForPocket(Pocket(i));
			if(FallbackItem != None && MyCurrentLoadOut.LoadOutSpec[i] != FallbackItem)
			{
				MyCurrentLoadOut.LoadOutSpec[i] = FallbackItem;
				bChanged = true;
			}
		}
	}

	return bChanged;
}

function LoadMultiPlayerLoadout()
{
    //create the loadout & send to the server, then destroy it
    SpawnLoadouts();
    DestroyLoadouts();
}

protected function SpawnLoadouts()
{
	EvaluateServerDisabledEquipment();
    LoadLoadOut( "CurrentMultiplayerLoadOut", true );
}

protected function DestroyLoadouts()
{
    if( MyCurrentLoadOut != None )
        MyCurrentLoadOut.destroy();
    MyCurrentLoadOut = None;
}

///////////////////////////
//Utility functions used for managing loadouts
///////////////////////////
function LoadLoadOut( String loadOutName, optional bool bForceSpawn )
{
    Super.LoadLoadOut( loadOutName, bForceSpawn );

    if(SanitizeLoadOutForCurrentRole())
    {
        SaveCurrentLoadout();
    }
    SwatGUIController(Controller).SetMPLoadOut( MyCurrentLoadOut );
}

function SaveCurrentLoadout() {
  SaveLoadOut( "CurrentMultiPlayerLoadout" );
}

function ChangeLoadOut( Pocket thePocket )
{
    local class<actor> theItem;
//log("[dkaplan] changing loadout for pocket "$GetEnum(Pocket,thePocket) );
    Super.ChangeLoadOut( thePocket );
    SaveCurrentLoadout(); //save to current loadout

    switch (thePocket)
    {
        case Pocket_PrimaryWeapon:
        case Pocket_PrimaryAmmo:
            SwatGUIController(Controller).SetMPLoadOutPocketWeapon( Pocket_PrimaryWeapon, MyCurrentLoadOut.LoadOutSpec[Pocket.Pocket_PrimaryWeapon], MyCurrentLoadOut.LoadOutSpec[Pocket.Pocket_PrimaryAmmo] );
            break;
        case Pocket_SecondaryWeapon:
        case Pocket_SecondaryAmmo:
            SwatGUIController(Controller).SetMPLoadOutPocketWeapon( Pocket_SecondaryWeapon, MyCurrentLoadOut.LoadOutSpec[Pocket.Pocket_SecondaryWeapon], MyCurrentLoadOut.LoadOutSpec[Pocket.Pocket_SecondaryAmmo] );
            break;
		    case Pocket_CustomSkin:
			      if(SanitizeLoadOutForCurrentRole())
			      {
			          SaveCurrentLoadout();
			          SwatGUIController(Controller).SetMPLoadOut( MyCurrentLoadOut );
			      }
			      else
			      {
			          SwatGUIController(Controller).SetMPLoadOutPocketCustomSkin( Pocket_CustomSkin, String(EquipmentList[thePocket].GetObject()) );
			      }
			      RefreshRoleEquipmentDisplay();
			      break;
        default:
            theItem = class<actor>(EquipmentList[thePocket].GetObject());
            SwatGUIController(Controller).SetMPLoadOutPocketItem( thePocket, theItem );
            break;
    }
}

protected function MagazineCountChange(GUIComponent Sender) {
  local GUINumericEdit SenderEdit;
  SenderEdit = GUINumericEdit(Sender);

  Super.MagazineCountChange(Sender);

  if(ActivePocket == Pocket_PrimaryWeapon) {
    SwatGUIController(Controller).SetMPLoadoutPrimaryAmmo(SenderEdit.Value);
  } else if(ActivePocket == Pocket_SecondaryWeapon) {
    SwatGUIController(Controller).SetMPLoadoutSecondaryAmmo(SenderEdit.Value);
  }

  SaveCurrentLoadout();
}


function bool CheckValidity( class EquipmentClass, eNetworkValidity type )
{
	// Check for server disabled equipment for the current role (Officer or Traitor)
	if(IsServerDisabledForCurrentRole(EquipmentClass))
	{
		return false;
	}

    return (type == NETVALID_MPOnly) || (Super.CheckValidity( EquipmentClass, type ));
}

function bool CheckCampaignValid( class EquipmentClass )
{
	local int MissionIndex;
	local int i;
	local int CampaignPath;
	local ServerSettings Settings;

	Settings = ServerSettings(PlayerOwner().Level.CurrentServerSettings);

	MissionIndex = (Settings.CampaignCOOP & -65536) >> 16;
	CampaignPath = Settings.CampaignCOOP & 65535;

	// Any equipment above the MissionIndex is currently unavailable
	if(Settings.IsCampaignCOOP() && CampaignPath == 0 && !Settings.bIsQMM)
	{	// We only do this for the original career, not for QMM coop
    	// Check first set of equipment
		for (i = MissionIndex + 1; i < class'SwatGame.SwatVanillaCareerPath'.default.Missions.Length; ++i)
			if (class'SwatGame.SwatVanillaCareerPath'.default.UnlockedEquipment[i] == EquipmentClass)
				return false;

	    // Check second set of equipment
		for(i = class'SwatGame.SwatVanillaCareerPath'.default.Missions.Length + MissionIndex + 1;
			i < class'SwatGame.SwatVanillaCareerPath'.default.UnlockedEquipment.Length;
			++i)
	      if(class'SwatGame.SwatVanillaCareerPath'.default.UnlockedEquipment[i] == EquipmentClass)
	        return false;
	}
	return true;
}

function bool CheckWeightBulkValidity()
{
	local float Weight;
	local float Bulk;

	Weight = MyCurrentLoadOut.GetTotalWeight();
	Bulk = MyCurrentLoadOut.GetTotalBulk();

	if(Weight > MyCurrentLoadOut.GetMaximumWeight())
	{
	    TooMuchWeightModal();
	    return false;
	}
	else if(Bulk > MyCurrentLoadOut.GetMaximumBulk())
	{
	    TooMuchBulkModal();
	    return false;
	}
	else if(MyCurrentLoadout.LoadOutSpec[0] == class'SwatEquipment.NoWeapon' &&
	  			MyCurrentLoadOut.LoadOutSpec[2] == class'SwatEquipment.NoWeapon')
	{
		NoWeaponModal();
		return false;
	}

	return true;
}

defaultproperties
{
  EquipmentOverWeightString="You are equipped with too much weight. Your loadout will be changed to the default if you don't adjust it."
  EquipmentOverBulkString="You are equipped with too much bulk. Your loadout will be changed to the default if you don't adjust it."
  NoWeaponString="You do not have a weapon. Your loadout will be changed to the default if you don't adjust it."
}
