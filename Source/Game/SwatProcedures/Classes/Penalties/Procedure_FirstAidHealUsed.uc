class Procedure_FirstAidHealUsed extends SwatGame.Procedure;

var config int PenaltyPerHeal;

var int NumHeals;

function OnOfficerHealed(Pawn HealedPawn)
{
    if (HealedPawn == None)
        return;

    NumHeals++;

    if (GetGame().DebugLeadership)
        log("[LEADERSHIP] "$class.name
            $" incremented NumHeals to "$NumHeals$" for "$HealedPawn.name);
}

function string Status()
{
    return string(NumHeals);
}

//interface IProcedure implementation
function int GetCurrentValue()
{
    if (GetGame().DebugLeadershipStatus)
        log("[LEADERSHIP] "$class.name
            $" is returning PenaltyPerHeal * NumHeals = "$PenaltyPerHeal$" * "$NumHeals);

    return PenaltyPerHeal * NumHeals;
}

function int GetPossible()
{
    return 0;
}
