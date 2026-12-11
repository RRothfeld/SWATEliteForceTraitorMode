class FirstAidKit extends SwatGame.EquipmentUsedOnOther
	implements ITacticalAid
	config(SwatEquipment);

var config float QualifyTime;

simulated function EquippedHook()
{
	Super.EquippedHook();
	UpdateHUD();
}

simulated function bool AllowedToPassItem()
{
	return false;
}

simulated function bool CanUseOnOtherNow(Actor Target)
{
	local Pawn TargetPawn;
	local SwatPlayer TargetPlayer;

	if (Owner != None && Owner.IsA('NetPlayerCoopSuspects'))
	{
		return false;
	}

	TargetPawn = Pawn(Target);
	if (TargetPawn == None || TargetPawn == Owner || !TargetPawn.IsA('NetPlayerCoop') || TargetPawn.IsA('NetPlayerCoopSuspects'))
	{
		return false;
	}

	if (!class'Pawn'.static.CheckConscious(TargetPawn) || TargetPawn.Health <= 0 || SwatPawn(TargetPawn).IsIncapacitated())
	{
		return true;
	}

	TargetPlayer = SwatPlayer(TargetPawn);
	if (TargetPlayer != None && TargetPlayer.IsBodilyInjured())
	{
		return true;
	}

	return false;
}

simulated function UsedHook()
{
	local Pawn TargetPawn;
	local bool bIsRevive;

	TargetPawn = Pawn(Other);
	bIsRevive = (TargetPawn != None
		&& (!class'Pawn'.static.CheckConscious(TargetPawn)
			|| TargetPawn.Health <= 0
			|| SwatPawn(TargetPawn).IsIncapacitated()));

	if (ThirdPersonModel != None)
	{
		if (bIsRevive)
		{
			ThirdPersonModel.TriggerEffectEvent('ReviveCompleted');
		}
		else
		{
			ThirdPersonModel.TriggerEffectEvent('HealCompleted');
		}
	}

	if (FirstPersonModel != None)
	{
		FirstPersonModel.Hide();
	}
	if (ThirdPersonModel != None)
	{
		ThirdPersonModel.Hide();
	}

	if (Level.NetMode != NM_Client && SwatGameInfo(Level.Game) != None)
	{
		if (bIsRevive)
		{
			SwatGameInfo(Level.Game).ReviveOfficer(Pawn(Owner), TargetPawn);
		}
		else
		{
			SwatGameInfo(Level.Game).HealOfficer(Pawn(Owner), TargetPawn);
		}
	}

	UpdateHUD();
}

// Switch back to primary/secondary weapon after using a First Aid Kit
simulated function EquipmentSlot GetSlotForReequip()
{
	local SwatGame.SwatGamePlayerController LPC;

	LPC = SwatGamePlayerController(Level.GetLocalPlayerController());

	if (Pawn(Owner) == None || Pawn(Owner).Controller != LPC)
	{
		return Slot_PrimaryWeapon;
	}

	if (LPC.bSecondaryWeaponLast)
	{
		return Slot_SecondaryWeapon;
	}
	return Slot_PrimaryWeapon;
}

function UpdateHUD()
{
	local SwatGame.SwatGamePlayerController LPC;
	local int ReserveKits;

	LPC = SwatGamePlayerController(Level.GetLocalPlayerController());

	if (Pawn(Owner) == None || Pawn(Owner).Controller != LPC || LPC == None || LPC.SwatPlayer == None)
	{
		return;
	}

	ReserveKits = LPC.SwatPlayer.GetTacticalAidAvailableCount(GetSlot());
	ReserveKits--; // Subtract the kit currently in hand
	if (ReserveKits < 0)
	{
		ReserveKits = 0;
	}

	if (LPC.HasHUDPage())
	{
		LPC.GetHUDPage().AmmoStatus.SetTacticalAidStatus(ReserveKits, self);
		LPC.GetHUDPage().UpdateWeight();
	}
}

// IAmAQualifiedUseEquipment implementation
simulated function float GetQualifyDuration()
{
	return QualifyTime;
}

simulated function float GetQualifyModifier()
{
	return 1.0;
}

// IAmUsedOnOther implementation
simulated protected function AssertOtherIsValid()
{
	assertWithDescription(Other != None && Other.IsA('NetPlayerCoop') && !Other.IsA('NetPlayerCoopSuspects'),
		"[FirstAidKit] AssertOtherIsValid() failed: Other is " $ Other);
}

static function bool IsUsableByPlayer()
{
	return true;
}

defaultproperties
{
	Slot=Slot_AmmoBandolier
	UnavailableAfterUsed=true
	QualifyTime=10.0
}
