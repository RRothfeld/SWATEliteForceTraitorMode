///////////////////////////////////////////////////////////////////////////////
// Minimal inert Controller attached to unpossessed NetPlayerCoopSuspects pawns
// (arrested or incapacitated) while they remain colliding with Health > 0.
//
// Engine.dll PawnCollisionHandler::IsCollisionRisk dereferences OtherPawn->Controller
// without a null check for any Pawn with bCollideActors && !bDeleteMe && Health > 0.
// Keeping this inert controller attached prevents GPF crashes when nearby AI pawns
// (SwatEnemy, SwatHostage, SwatOfficer) run UpdateCollisionAvoidance.

class SuspectInertController extends Engine.Controller;

auto state Inert
{
	ignores SeePlayer, HearNoise, KilledBy, NotifyBump, HitWall, NotifyPhysicsVolumeChange, NotifyHeadVolumeChange, Falling, Trigger;

	function BeginState()
	{
		Disable('Tick');
	}
}

defaultproperties
{
	bIsPlayer=false
}
