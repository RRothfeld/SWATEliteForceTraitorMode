class IAmCuffed extends Engine.HandheldEquipment;

//The IAmCuffed HandheldEquipment handles what a Pawn's
//  Hands and Pawn is doing while it is cuffed.

simulated function bool AllowedToPassItem()
{
	// we are not allowed to pass Cuffs, Detonator, or the Toolkit
	return false;
}

simulated function SelectModelClasses(out class<HandheldEquipmentModel> SelectedFirstPersonModelClass, out class<HandheldEquipmentModel> SelectedThirdPersonModelClass)
{
	Super.SelectModelClasses(SelectedFirstPersonModelClass, SelectedThirdPersonModelClass);

	// Players in COOP (e.g. traitors) need the MP third-person cuffed animations rather than the AI kneeling ones
	if (Level.NetMode != NM_Standalone && Owner != None && Owner.IsA('SwatPlayer') && MPThirdPersonModelClass != None)
		SelectedThirdPersonModelClass = MPThirdPersonModelClass;
}

defaultproperties
{
    Slot=SLOT_IAmCuffed
    PlayerCanUnequip=false
}
