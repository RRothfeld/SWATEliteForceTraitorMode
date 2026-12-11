class Procedure_FirstAidReviveUsed extends SwatGame.Procedure;

var config int PenaltyPerRevive;

var int NumRevives;

function OnOfficerRevived(Pawn RevivedOldPawn)
{
    if (RevivedOldPawn == None)
        return;

    NumRevives++;

    if (GetGame().DebugLeadership)
        log("[LEADERSHIP] "$class.name
            $" incremented NumRevives to "$NumRevives$" for "$RevivedOldPawn.name);
}

function string Status()
{
    return string(NumRevives);
}

//interface IProcedure implementation
function int GetCurrentValue()
{
    if (GetGame().DebugLeadershipStatus)
        log("[LEADERSHIP] "$class.name
            $" is returning PenaltyPerRevive * NumRevives = "$PenaltyPerRevive$" * "$NumRevives);

    return PenaltyPerRevive * NumRevives;
}

function int GetPossible()
{
    return 0;
}
