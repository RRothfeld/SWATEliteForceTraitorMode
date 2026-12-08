///////////////////////////////////////////////////////////////////////////////
// ReturnToPostGoal.uc - ReturnToPostGoal class
// Low-priority goal that walks a calm suspect back to their original post after
// player control is released, yielding immediately to combat/barricade/investigate.

class ReturnToPostGoal extends SwatCharacterGoal;
///////////////////////////////////////////////////////////////////////////////

var(parameters) vector	Destination;
var(parameters) rotator	PostRotation;
var(parameters) bool	bHasPostRotation;

///////////////////////////////////////////////////////////////////////////////
// Overloaded Constructor

overloaded function construct(AI_Resource r, vector inDestination, rotator inPostRotation, bool inHasPostRotation)
{
	super.construct(r, priority);

	Destination      = inDestination;
	PostRotation     = inPostRotation;
	bHasPostRotation = inHasPostRotation;
}

///////////////////////////////////////////////////////////////////////////////
defaultproperties
{
	priority           = 40
	goalName           = "ReturnToPost"
	bPermanent         = false
	bTerminateIfStolen = true
}
