interface IAmUsedByWedge;

function OnUsedByWedge(optional Pawn User);

//return the time to qualify to use this with a Wedge
simulated function float GetQualifyTimeForWedge();
