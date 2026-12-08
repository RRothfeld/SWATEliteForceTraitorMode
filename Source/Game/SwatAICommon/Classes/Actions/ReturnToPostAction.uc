///////////////////////////////////////////////////////////////////////////////
// ReturnToPostAction.uc - ReturnToPostAction class
// Walks a calm suspect back to their original post and restores facing direction.

class ReturnToPostAction extends SwatCharacterAction;
///////////////////////////////////////////////////////////////////////////////

var private MoveToLocationGoal			CurrentMoveToLocationGoal;
var private RotateTowardRotationGoal	CurrentRotateTowardRotationGoal;

var(parameters) vector					Destination;
var(parameters) rotator					PostRotation;
var(parameters) bool					bHasPostRotation;

///////////////////////////////////////////////////////////////////////////////
// Cleanup

function cleanup()
{
	super.cleanup();

	if (CurrentMoveToLocationGoal != None)
	{
		CurrentMoveToLocationGoal.Release();
		CurrentMoveToLocationGoal = None;
	}

	if (CurrentRotateTowardRotationGoal != None)
	{
		CurrentRotateTowardRotationGoal.Release();
		CurrentRotateTowardRotationGoal = None;
	}

	m_Pawn.ChangeAnimation();
}

///////////////////////////////////////////////////////////////////////////////
// Sub-Behavior Messages

function goalNotAchievedCB(AI_Goal goal, AI_Action child, ACT_ErrorCodes errorCode)
{
	super.goalNotAchievedCB(goal, child, errorCode);

	// If path is blocked (e.g. wedged door), stop gracefully and resume idling where we are
	InstantFail(errorCode);
}

///////////////////////////////////////////////////////////////////////////////
// State Code

latent function MoveBackToPost()
{
	CurrentMoveToLocationGoal = new class'MoveToLocationGoal'(movementResource(), achievingGoal.Priority, Destination);
	assert(CurrentMoveToLocationGoal != None);
	CurrentMoveToLocationGoal.AddRef();

	CurrentMoveToLocationGoal.SetRotateTowardsFirstPoint(true);
	CurrentMoveToLocationGoal.SetRotateTowardsPointsDuringMovement(true);
	CurrentMoveToLocationGoal.SetShouldWalkEntireMove(true);
	CurrentMoveToLocationGoal.SetShouldCloseOpenedDoors(true);
	CurrentMoveToLocationGoal.SetShouldNotCloseInitiallyOpenDoors(true);
	CurrentMoveToLocationGoal.SetAcceptNearbyPath(true);
	CurrentMoveToLocationGoal.SetMoveToThreshold(48.0);

	CurrentMoveToLocationGoal.postGoal(self);
	WaitForGoal(CurrentMoveToLocationGoal);
	CurrentMoveToLocationGoal.unPostGoal(self);

	CurrentMoveToLocationGoal.Release();
	CurrentMoveToLocationGoal = None;
}

latent function RotateToPostRotation()
{
	CurrentRotateTowardRotationGoal = new class'RotateTowardRotationGoal'(movementResource(), achievingGoal.Priority, PostRotation);
	assert(CurrentRotateTowardRotationGoal != None);
	CurrentRotateTowardRotationGoal.AddRef();

	CurrentRotateTowardRotationGoal.postGoal(self);
	WaitForGoal(CurrentRotateTowardRotationGoal);
	CurrentRotateTowardRotationGoal.unPostGoal(self);

	CurrentRotateTowardRotationGoal.Release();
	CurrentRotateTowardRotationGoal = None;
}

state Running
{
Begin:
	while (!resource.requiredResourcesAvailable(achievingGoal.priority, achievingGoal.priority))
		yield();

	// Claim arms like PatrolAction so higher-priority behaviors (combat/investigate/barricade) interrupt cleanly
	useResources(class'AI_Resource'.const.RU_ARMS);

	if (VSize(m_Pawn.Location - Destination) > 64.0)
	{
		MoveBackToPost();
	}

	if (bHasPostRotation)
	{
		RotateToPostRotation();
	}

	succeed();
}

///////////////////////////////////////////////////////////////////////////////
defaultproperties
{
	satisfiesGoal = class'ReturnToPostGoal'
}
