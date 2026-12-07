class SwatServerSetupEquipmentPanel extends SwatGUIPanel
	;

var SwatServerSetupMenu SwatServerSetupMenu;

var(SWATGui) public EditInline Config GUIComboBox MyLessLethalBox;
var(SWATGui) protected EditInline Config GUIListBox MyAvailableEquipment;
var(SWATGui) protected EditInline Config GUIListBox MyDisabledEquipment;
var(SWATGui) protected EditInline Config GUIButton AddEquipment;
var(SWATGui) protected EditInline Config GUIButton RemoveEquipment;
var(SWATGui) protected EditInline Config GUIButton MyRoleToggleButton;
var(SWATGui) protected EditInline Config GUILabel MyDisabledLabel;

var private array<class> DisabledOfficerEquipment;
var private array<class> DisabledTraitorEquipment;
var private bool bEditingTraitors;

function SetSubComponentsEnabled(bool bSetEnabled)
{
	MyLessLethalBox.SetEnabled(bSetEnabled);
	MyAvailableEquipment.SetEnabled(bSetEnabled);
	MyDisabledEquipment.SetEnabled(bSetEnabled);
	AddEquipment.SetEnabled(bSetEnabled);
	RemoveEquipment.SetEnabled(bSetEnabled);
	if (MyRoleToggleButton != None)
	{
		MyRoleToggleButton.SetEnabled(true);
	}
}

function InternalOnActivate()
{
	SetSubComponentsEnabled( SwatServerSetupMenu.bIsAdmin );

	AddEquipment.OnClick = AddSelectedEquipment;
	RemoveEquipment.OnClick = RemoveSelectedEquipment;
	if (MyRoleToggleButton != None)
	{
		MyRoleToggleButton.OnClick = ToggleRoleClicked;
	}
}

//
event HandleParameters(string Param1, string Param2, optional int Param3)
{
	LoadServerSettings( !SwatServerSetupMenu.bIsAdmin );
}

private function ToggleRoleClicked(GUIComponent Sender)
{
	bEditingTraitors = !bEditingTraitors;
	RefreshEquipmentLists();
}

private function bool IsClassInList(class TargetClass, array<class> List)
{
	local int i;

	for(i = 0; i < List.Length; i++)
	{
		if(List[i] == TargetClass)
		{
			return true;
		}
	}

	return false;
}

private function ParseDisabledList(string ClassListString, out array<class> OutClasses)
{
	local array<string> SplitClasses;
	local class LoadedClass;
	local int i;

	OutClasses.Length = 0;
	Split(ClassListString, ",", SplitClasses);
	for(i = 0; i < SplitClasses.Length; i++)
	{
		if(SplitClasses[i] == "")
		{
			continue;
		}
		LoadedClass = class<Equipment>(DynamicLoadObject(SplitClasses[i], class'Class'));
		if(LoadedClass != None && !IsClassInList(LoadedClass, OutClasses))
		{
			OutClasses[OutClasses.Length] = LoadedClass;
		}
	}
}

private function string JoinDisabledList(array<class> Classes)
{
	local int i;
	local string S;

	for(i = 0; i < Classes.Length; i++)
	{
		if(Classes[i] != None)
		{
			S = S $ string(Classes[i]) $ ",";
		}
	}

	return S;
}

private function SetActiveListDisabled(class EquipClass, bool bDisable)
{
	local int i;

	if(EquipClass == None)
	{
		return;
	}

	if(bEditingTraitors)
	{
		if(bDisable)
		{
			if(!IsClassInList(EquipClass, DisabledTraitorEquipment))
			{
				DisabledTraitorEquipment[DisabledTraitorEquipment.Length] = EquipClass;
			}
		}
		else
		{
			for(i = 0; i < DisabledTraitorEquipment.Length; i++)
			{
				if(DisabledTraitorEquipment[i] == EquipClass)
				{
					DisabledTraitorEquipment.Remove(i, 1);
					break;
				}
			}
		}
	}
	else
	{
		if(bDisable)
		{
			if(!IsClassInList(EquipClass, DisabledOfficerEquipment))
			{
				DisabledOfficerEquipment[DisabledOfficerEquipment.Length] = EquipClass;
			}
		}
		else
		{
			for(i = 0; i < DisabledOfficerEquipment.Length; i++)
			{
				if(DisabledOfficerEquipment[i] == EquipClass)
				{
					DisabledOfficerEquipment.Remove(i, 1);
					break;
				}
			}
		}
	}
}

private function RefreshEquipmentLists()
{
	local class H;
	local class<Equipment> HE;
	local class Base;
	local bool bDisabled;

	MyAvailableEquipment.List.Clear();
	MyDisabledEquipment.List.Clear();

	Base = class'Engine.Equipment';
	foreach AllClasses(Base, H)
	{
		HE = class<Equipment>(H);

		if(!HE.static.IsUsableByPlayer())
		{
			continue;
		}

		if(bEditingTraitors)
		{
			bDisabled = IsClassInList(H, DisabledTraitorEquipment);
		}
		else
		{
			bDisabled = IsClassInList(H, DisabledOfficerEquipment);
		}

		if(bDisabled)
		{
			MyDisabledEquipment.List.Add(HE.static.GetFriendlyName(), , string(H));
		}
		else
		{
			MyAvailableEquipment.List.Add(HE.static.GetFriendlyName(), , string(H));
		}
	}

	if(MyRoleToggleButton != None)
	{
		if(bEditingTraitors)
		{
			MyRoleToggleButton.SetCaption("Role: Traitors");
		}
		else
		{
			MyRoleToggleButton.SetCaption("Role: Officers");
		}
	}

	if(MyDisabledLabel != None)
	{
		if(bEditingTraitors)
		{
			MyDisabledLabel.SetCaption("Disabled (Traitors)");
		}
		else
		{
			MyDisabledLabel.SetCaption("Disabled (Officers)");
		}
	}
}

function AddSelectedEquipment(GUIComponent Sender)
{
	local string Name;
	local string Extra;

	if(MyAvailableEquipment.List.GetIndex() < 0)
	{
		return;
	}

	Name = MyAvailableEquipment.List.Get();
	Extra = MyAvailableEquipment.List.GetExtra();

	MyAvailableEquipment.List.Remove(MyAvailableEquipment.List.GetIndex());
	MyDisabledEquipment.List.Add(Name, , Extra);
	SetActiveListDisabled(class<Equipment>(DynamicLoadObject(Extra, class'Class')), true);
}

function RemoveSelectedEquipment(GUIComponent Sender)
{
	local string Name;
	local string Extra;

	if(MyDisabledEquipment.List.GetIndex() < 0)
	{
		return;
	}

	Name = MyDisabledEquipment.List.Get();
	Extra = MyDisabledEquipment.List.GetExtra();

	MyDisabledEquipment.List.Remove(MyDisabledEquipment.List.GetIndex());
	MyAvailableEquipment.List.Add(Name, , Extra);
	SetActiveListDisabled(class<Equipment>(DynamicLoadObject(Extra, class'Class')), false);
}

function SaveServerSettings()
{
	// the stuff done here was moved to SwatServerSetupAdminPanel.uc
}

// Creates a comma-delimited list of disabled officer equipment classes
// For instance, "SwatEquipment.ColtM1911HG,SwatEquipment.BreachingSG" disables the M1911 and the Breaching Shotgun
function string GetDisabledEquipmentClasses()
{
	return JoinDisabledList(DisabledOfficerEquipment);
}

// Creates a comma-delimited list of disabled traitor equipment classes
function string GetDisabledTraitorEquipmentClasses()
{
	return JoinDisabledList(DisabledTraitorEquipment);
}

// Loads up the server settings
function LoadServerSettings(bool bReadOnly)
{
	local int i;
	local ServerSettings Settings;
	local SwatGameReplicationInfo SGRI;
	local string LessLethalLoadoutName;
	local string OfficerList;
	local string TraitorList;

	//
	if( bReadOnly )
	{
		Settings = ServerSettings(PlayerOwner().Level.CurrentServerSettings);
		LessLethalLoadoutName = "";

		SGRI = SwatGameReplicationInfo(PlayerOwner().GameReplicationInfo);
		if(SGRI != None && SGRI.HasSyncedDisabledEquipment())
		{
			OfficerList = SGRI.GetSyncedDisabledEquipment();
			TraitorList = SGRI.GetSyncedDisabledTraitorEquipment();
		}
		else if(PlayerOwner().Level.NetMode == NM_Client)
		{
			OfficerList = "";
			TraitorList = "";
		}
		else if(Settings != None)
		{
			OfficerList = Settings.DisabledEquipment;
			TraitorList = Settings.DisabledTraitorEquipment;
		}
	}
	else
	{	// This might cause issues if the menu gets loaded by someone who doesn't have the loadout in question...just leaving this alone for now
		Settings = ServerSettings(PlayerOwner().Level.PendingServerSettings);
		LessLethalLoadoutName = class'SwatGame.SwatAdmin'.default.LessLethalLoadoutName;

		SGRI = SwatGameReplicationInfo(PlayerOwner().GameReplicationInfo);
		if(PlayerOwner().Level.NetMode == NM_Client && SGRI != None && SGRI.HasSyncedPendingDisabledEquipment())
		{
			OfficerList = SGRI.GetSyncedPendingDisabledEquipment();
			TraitorList = SGRI.GetSyncedPendingDisabledTraitorEquipment();
		}
		else if(PlayerOwner().Level.NetMode == NM_Client)
		{
			OfficerList = "";
			TraitorList = "";
		}
		else if(Settings != None)
		{
			OfficerList = Settings.DisabledEquipment;
			TraitorList = Settings.DisabledTraitorEquipment;
		}
	}

	// Figure out what classes are disabled for Officers and Traitors
	ParseDisabledList(OfficerList, DisabledOfficerEquipment);
	ParseDisabledList(TraitorList, DisabledTraitorEquipment);

	bEditingTraitors = false;
	RefreshEquipmentLists();

	MyLessLethalBox.List.Clear();

	// Populate the list of loadouts and set the loadout to match
	for( i = 0; i < GC.CustomEquipmentLoadouts.Length; i++ )
	{
		MyLessLethalBox.AddItem(GC.CustomEquipmentLoadoutFriendlyNames[i],,GC.CustomEquipmentLoadouts[i]);
	}
	MyLessLethalBox.List.FindExtra(LessLethalLoadoutName);
}

defaultproperties
{
	OnActivate=InternalOnActivate
}
