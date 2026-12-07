///////////////////////////////////////////////////////////////////////////////
// The GRI is used to house GameInfo variables that clients and other objects
// not on the server need to know about (or have access to). Normally, the GRI
// replicates everything from server down to client, but you can use it for
// certain things, like to allow clients to change variables the GameInfo
// relies on. If you decide to use the GRI like this, it's recommended that
// you replicate functions from client to server that then change the variable
// you want.

class SwatGameReplicationInfo extends Engine.GameReplicationInfo;

import enum ObjectiveStatus from SwatGame.Objective;
import enum EEntryType from SwatStartPointBase;
import enum EMPMode from Engine.Repo;


// @NOTE: Hardcoded max player size
const MAX_PLAYERS = 16;
var SwatPlayerReplicationInfo PRIStaticArray[MAX_PLAYERS];

var float ServerCountdownTime;

// These two variables are initially zero. Once they are set, they will be set
// to either 1 (don't show names) or 2 (do show names). We do this because the
// clients need to know when these variables have been replicated to them, and
// if we just used a bool, they couldn't tell whether false meant "really
// false" or "false because it hasn't been replicated yet".
var int ShowTeammateNames;

var int TotalNumberOfBombs;
var int DiffusedBombs;


var int RoundTime;
var int SpecialTime;


var int TimedObjectiveIndex;

//true if we are waiting for players to reconnect and all current players are ready
var bool bWaitingForPlayers;

var protected PlayerReplicationInfo PlayerWithItem;

// Track doors locked by SWAT outside SwatDoor to avoid shifting native SwatDoor fields.
var private array<SwatDoor> SwatLockedDoors;

// Track door wedges placed by traitors (replicated to clients so focus prompts match).
const MAX_TRAITOR_WEDGES = 64;
var private DeployedWedgeBase TraitorWedgedWedges[MAX_TRAITOR_WEDGES];

// Synchronize server disabled equipment lists via GRI so clients never rely on local SwatGuiState.ini.
const MAX_DISABLED_EQUIP_CHUNKS = 20;
const DISABLED_EQUIP_CHUNK_SIZE = 200;
var private string SyncedDisabledEquipmentChunks[MAX_DISABLED_EQUIP_CHUNKS];
var private string SyncedDisabledTraitorEquipmentChunks[MAX_DISABLED_EQUIP_CHUNKS];
var private byte DisabledEquipmentSyncVersion;
var private string SyncedPendingDisabledEquipmentChunks[MAX_DISABLED_EQUIP_CHUNKS];
var private string SyncedPendingDisabledTraitorEquipmentChunks[MAX_DISABLED_EQUIP_CHUNKS];
var private byte PendingDisabledEquipmentSyncVersion;

var private array<class> CachedSyncedDisabledEquipment;
var private array<class> CachedSyncedDisabledTraitorEquipment;
var private string CachedSyncedDisabledEquipmentStr;
var private string CachedSyncedDisabledTraitorEquipmentStr;
var private bool bSyncedDisabledCacheBuilt;

///////////////////////////////////////////////////////////////////////////////
//Objectives
const MAX_OBJECTIVES = 30;
var byte ObjectiveHidden[MAX_OBJECTIVES];
var String ObjectiveNames[MAX_OBJECTIVES];
var ObjectiveStatus ObjectiveStatus[MAX_OBJECTIVES];

//Procedures
const MAX_PROCEDURES = 30;
var String ProcedureCalculations[MAX_PROCEDURES];
var int ProcedureValue[MAX_PROCEDURES];
var int ProcedurePossible[MAX_PROCEDURES];

///////////////////////////////////////////////////////////////////////////////

var ReferendumManager RefMgr;

var String NextMap;

replication
{
	reliable if ( bNetDirty && (Role == ROLE_Authority) )
		NextMap, ServerCountdownTime, ShowTeammateNames,
        TotalNumberOfBombs, DiffusedBombs,
        ObjectiveHidden, ObjectiveNames, ObjectiveStatus, ProcedureCalculations, ProcedureValue,
        RoundTime, SpecialTime, TimedObjectiveIndex, bWaitingForPlayers,
		RefMgr, PlayerWithItem, TraitorWedgedWedges,
		SyncedDisabledEquipmentChunks, SyncedDisabledTraitorEquipmentChunks, DisabledEquipmentSyncVersion,
		SyncedPendingDisabledEquipmentChunks, SyncedPendingDisabledTraitorEquipmentChunks, PendingDisabledEquipmentSyncVersion;
}

///////////////////////////////////////////////////////////////////////////////

simulated function PostNetBeginPlay()
{
    Super.PostNetBeginPlay();

    // The repo needs to know what the game replication info is.
    SwatRepo(Level.GetRepo()).SetSGRI( self );

    ClearScoring();

	if (RefMgr == None && Level.NetMode != NM_Client)
		RefMgr = Spawn(class'ReferendumManager');
}

simulated function PostBeginPlay()
{
	Super.PostBeginPlay();

    // The repo needs to know what the game replication info is.
    SwatRepo(Level.GetRepo()).SetSGRI( self );

    ClearScoring();
}

simulated function AddPRI(PlayerReplicationInfo PRI)
{
    local int i;

    Super.AddPRI(PRI);

    for (i = 0; i < ArrayCount(PRIStaticArray); ++i)
    {
        if (PRIStaticArray[i] == None)
        {
            PRIStaticArray[i] = SwatPlayerReplicationInfo(PRI);
            break;
        }
    }
}


simulated function RemovePRI(PlayerReplicationInfo PRI)
{
    local int i;

    Super.RemovePRI(PRI);

    for (i = 0; i < ArrayCount(PRIStaticArray); ++i)
    {
        if (PRIStaticArray[i] == PRI)
        {
            PRIStaticArray[i] = None;
            break;
        }
    }
}

simulated function int NumPlayers()
{
    local int i, total;

    for(i = 0; i < ArrayCount(PRIStaticArray); ++i)
    {
        if (PRIStaticArray[i] != None)
            total++;
    }

    return total;
}

function SetWaitingForPlayers( bool WaitingForReconnects )
{
    bWaitingForPlayers = WaitingForReconnects && AllPlayersAreReady();
}

// Execute only on server.
function bool AllPlayersAreReady()
{
    local int i;

    for ( i = 0; i < ArrayCount(PRIStaticArray); ++i )
    {
        if ( PRIStaticArray[i] != None )
        {
            if ( !PRIStaticArray[i].GetPlayerIsReady() )
            {
                return false;
            }
        }
    }

    return true;
}


// Execute only on server.
function bool ResetPlayerReadyValues()
{
    local int i;

    for ( i = 0; i < ArrayCount(PRIStaticArray); ++i )
    {
        if ( PRIStaticArray[i] != None )
        {
            PRIStaticArray[i].ResetPlayerIsReady();
        }
    }

    return true;
}


// Execute only on server.
function ResetPlayerScoresForMPQuickRestart()
{
    local int i;

    for ( i = 0; i < ArrayCount(PRIStaticArray); ++i )
    {
        if ( PRIStaticArray[i] != None )
        {
            PRIStaticArray[i].netScoreInfo.ResetForMPQuickRestart();
        }
    }
}

simulated function LogScoring( SwatRepo Repo )
{
    local int i;

    log( "SCORING: >>> Objectives" );
    for( i = 0; i < MAX_OBJECTIVES && i < Repo.MissionObjectives.Objectives.Length; i++ )
    {
        if( Repo.MissionObjectives.Objectives[i] != None )
            log( "SCORING: ... "$Repo.MissionObjectives.Objectives[i].Description$", Status = "$ObjectiveStatus[i] );
    }

    log( "\nSCORING: >>> Procedures" );
    for( i = 0; i < MAX_PROCEDURES && i < Repo.Procedures.Procedures.Length; i++ )
    {
        if( Repo.Procedures.Procedures[i] != None )
            log( "SCORING: ... "$Repo.Procedures.Procedures[i].Description$", Calculations = "$ProcedureCalculations[i]$", Value = "$ProcedureValue[i] );
    }
}

function ClearScoring()
{
    local int i;

    for( i = 0; i < MAX_OBJECTIVES; i++ )
    {
        ObjectiveStatus[i] = ObjectiveStatus_InProgress;
    }

    for( i = 0; i < MAX_PROCEDURES; i++ )
    {
        ProcedureCalculations[i] = "";
        ProcedureValue[i] = 0;
    }
}

///////////////////////////////////////////////////////////////////////////////
// Broadcast routing -previously done through the PlayerController
///////////////////////////////////////////////////////////////////////////////

// Called on the server instead of ClientGotoState() when we need to interrupt
// things first.
function NotifyClientsToInterruptAndGotoState( Pawn ThePlayer, name Reason, name NewControllerState, name NewPawnState )
{
    local SwatGamePlayerController SGPC;
    local Controller current;

    mplog( self$"---SGPC::NotifyClientsToInterruptAndGotoState()." );
    mplog( "...Pawn="$ThePlayer );
    mplog( "...Reason="$Reason );
    mplog( "...NewControllerState="$NewControllerState );
    mplog( "...NewPawnState="$NewPawnState );

    Assert( Level.NetMode == NM_ListenServer || Level.NetMode == NM_DedicatedServer );

    for ( current = Level.ControllerList; current != None; current = current.NextController )
    {
        SGPC = SwatGamePlayerController( current );
        if ( SGPC != None )
        {
            SGPC.ClientInterruptAndGotoState( ThePlayer, Reason, NewControllerState, NewPawnState );
        }
    }
}

// Called on the server to tell all clients to interrupt their current states.
function NotifyClientsToInterruptState( Pawn ThePlayer, name Reason )
{
    local SwatGamePlayerController SGPC;
    local Controller current;

    mplog( self$"---SGPC::NotifyClientsToInterruptState()." );
    mplog( "...Pawn="$ThePlayer );
    mplog( "...Reason="$Reason );

    Assert( Level.NetMode == NM_ListenServer || Level.NetMode == NM_DedicatedServer );

    for ( current = Level.ControllerList; current != None; current = current.NextController )
    {
        SGPC = SwatGamePlayerController( current );
        if ( SGPC != None )
        {
            SGPC.ClientInterruptState( ThePlayer, Reason );
        }
    }
}

// RPC on server to trigger dynamic music on remote clients
function ServerTriggerDynamicMusic()
{
    local Controller Itr;

    Itr = Level.ControllerList;
    for ( Itr = Level.ControllerList; Itr != None; Itr = Itr.NextController )
    {
        if ( Itr.IsA ( 'SwatGamePlayerController' ) )
            SwatGamePlayerController(Itr).ClientTriggerDynamicMusic();
    }
}


function SetObjectiveVisibility( name ObjectiveName, bool Visible )
{
    local Controller Itr;
    local PlayerController LPC;

    SwatRepo(Level.GetRepo()).SetObjectiveVisibility( ObjectiveName, Visible );

    LPC = Level.GetLocalPlayerController();
    Itr = Level.ControllerList;
    for ( Itr = Level.ControllerList; Itr != None; Itr = Itr.NextController )
    {
        if ( Itr.IsA ( 'SwatGamePlayerController' ) && Itr != LPC )
            SwatGamePlayerController(Itr).ClientSetObjectiveVisibility( string(ObjectiveName), Visible );
    }
}


function OnMissionEnded()
{
    local int i;

    for( i = 0; i < MAX_PLAYERS; i++ )
    {
        if( PRIStaticArray[i] != None )
            PRIStaticArray[i].OnMissionEnded();
    }

    RoundTime = 0;
    SpecialTime = 0;
}

// Let the server pick which sound to play, used when we want to play a specific sound on all clients
function int ServerChooseSoundEffectToPlay( name EffectSpecification, Actor Source, Actor Target, Material TargetMaterial )
{
    local SoundEffectsSubsystem SoundSys;
    local SoundEffectSpecification SoundSpec;
    local SoundRef SoundRef;

    SoundSys = SoundEffectsSubsystem(EffectsSystem(Level.EffectsSystem).GetSubsystem('SoundEffectsSubsystem'));

	// Do the lookup of the effect spec locally
    SoundSpec = SoundEffectSpecification(SoundSys.FindEffectSpecification(EffectSpecification));

	// Get the sound to play from the specification
    SoundRef = SoundSpec.PickSoundToPlay(SoundSys.GetSoundMaterialFlags(TargetMaterial));

    return SoundRef.SoundSetIndex;
}

function StartReferendum(PlayerController PC, class<Voting.Referendum> ReferendumClass, optional PlayerController Target, optional String TargetStr)
{
	if(RefMgr == None)
		return;

	if(!ServerSettings(Level.CurrentServerSettings).bAllowReferendums)
	{
		Level.Game.Broadcast(None, "", 'ReferendumsDisabled', PC);
		return;
	}

	if(RefMgr.StartNewReferendum(PC, ReferendumClass, Target, TargetStr))
	{
		VoteYes(PC);
	}
}

function StartReferendumForPlayer(PlayerController PC, class<Voting.Referendum> ReferendumClass, string PlayerName)
{
	local PlayerController Target;

	foreach DynamicActors(class'PlayerController', Target)
	{
		if(Target.PlayerReplicationInfo.PlayerName ~= PlayerName)
		{
			StartReferendum(PC, ReferendumClass, Target);
			return;
		}
	}
}

function VoteYes(PlayerController PC)
{
	if (RefMgr == None)
		return;

	mplog(PC.PlayerReplicationInfo.PlayerName $ " submitted a yes vote");

	if (RefMgr.SubmitYesVote(PC.PlayerReplicationInfo.PlayerId, PC.PlayerReplicationInfo.Team))
	{
		if (RefMgr.GetTeam() != None)
			Level.Game.BroadcastTeam(PC, PC.PlayerReplicationInfo.PlayerName, 'YesVote');
		else
			Level.Game.Broadcast(PC, PC.PlayerReplicationInfo.PlayerName, 'YesVote');
	}
}

function VoteNo(PlayerController PC)
{
	if (RefMgr == None)
		return;

	mplog(PC.PlayerReplicationInfo.PlayerName $ " submitted a no vote");

	if (RefMgr.SubmitNoVote(PC.PlayerReplicationInfo.PlayerId, PC.PlayerReplicationInfo.Team))
	{
		if (RefMgr.GetTeam() != None)
			Level.Game.BroadcastTeam(PC, PC.PlayerReplicationInfo.PlayerName, 'NoVote');
		else
			Level.Game.Broadcast(PC, PC.PlayerReplicationInfo.PlayerName, 'NoVote');
	}
}

///////////////////////////////////////////////////////////////////////////////

simulated function SetPlayerWithItem(PlayerReplicationInfo NewPlayer)
{
    local SwatGamePlayerController LPC;

	PlayerWithItem = NewPlayer;

	LPC = SwatGamePlayerController(Level.GetLocalPlayerController());
	if (LPC != None)
		LPC.GetHUDPage().OnSmashAndGrabItemOwnerChange(NewPlayer);
}

simulated function PostNetReceive()
{
	if (Role != ROLE_Authority)
	{
		SetPlayerWithItem(PlayerWithItem);
	}
}

private function ClearTraitorWedges()
{
	local int i;

	for (i = 0; i < MAX_TRAITOR_WEDGES; ++i)
	{
		TraitorWedgedWedges[i] = None;
	}
}

function Reset()
{
	Super.Reset();
	SwatLockedDoors.Remove(0, SwatLockedDoors.Length);
	ClearTraitorWedges();
}

simulated event Destroyed()
{
	SwatLockedDoors.Remove(0, SwatLockedDoors.Length);
	ClearTraitorWedges();
	Super.Destroyed();
}

function SetWedgeDeployedByTraitor(DeployedWedgeBase Wedge, bool bByTraitor)
{
	local int i;
	local int FirstEmpty;

	if (Wedge == None)
		return;

	FirstEmpty = -1;
	for (i = 0; i < MAX_TRAITOR_WEDGES; ++i)
	{
		if (TraitorWedgedWedges[i] == Wedge)
		{
			if (!bByTraitor)
			{
				TraitorWedgedWedges[i] = None;
			}
			return;
		}
		else if (FirstEmpty == -1 && TraitorWedgedWedges[i] == None)
		{
			FirstEmpty = i;
		}
	}

	if (bByTraitor && FirstEmpty != -1)
	{
		TraitorWedgedWedges[FirstEmpty] = Wedge;
	}
}

simulated function bool IsWedgeDeployedByTraitor(DeployedWedgeBase Wedge)
{
	local int i;

	if (Wedge == None)
		return false;

	for (i = 0; i < MAX_TRAITOR_WEDGES; ++i)
	{
		if (TraitorWedgedWedges[i] == Wedge)
			return true;
	}

	return false;
}

function SetDoorLockedBySwat(SwatDoor Door, bool bLocked)
{
	local int i;

	if (Door == None)
		return;

	for (i = 0; i < SwatLockedDoors.Length; ++i)
	{
		if (SwatLockedDoors[i] == Door)
		{
			if (!bLocked)
				SwatLockedDoors.Remove(i, 1);
			return;
		}
	}

	if (bLocked)
		SwatLockedDoors[SwatLockedDoors.Length] = Door;
}

function bool IsDoorLockedBySwat(SwatDoor Door)
{
	local int i;

	if (Door == None)
		return false;

	for (i = 0; i < SwatLockedDoors.Length; ++i)
	{
		if (SwatLockedDoors[i] == Door)
			return true;
	}

	return false;
}

private function SplitStringToChunks(string Source, out array<string> OutChunks)
{
	local array<string> Tokens;
	local string CurrentChunk;
	local string Token;
	local int i;

	OutChunks.Length = 0;
	if (Source == "")
		return;

	Split(Source, ",", Tokens);
	for (i = 0; i < Tokens.Length; ++i)
	{
		if (Tokens[i] == "")
			continue;

		Token = Tokens[i] $ ",";
		if (CurrentChunk != "" && Len(CurrentChunk) + Len(Token) > DISABLED_EQUIP_CHUNK_SIZE)
		{
			if (OutChunks.Length < MAX_DISABLED_EQUIP_CHUNKS)
				OutChunks[OutChunks.Length] = CurrentChunk;
			CurrentChunk = "";
		}

		CurrentChunk = CurrentChunk $ Token;
	}

	if (CurrentChunk != "" && OutChunks.Length < MAX_DISABLED_EQUIP_CHUNKS)
		OutChunks[OutChunks.Length] = CurrentChunk;
}

function SetSyncedDisabledEquipment(string NewDisabledEquipment, string NewDisabledTraitorEquipment)
{
	local array<string> Chunks;
	local int i;

	SplitStringToChunks(NewDisabledEquipment, Chunks);
	for (i = 0; i < MAX_DISABLED_EQUIP_CHUNKS; ++i)
	{
		if (i < Chunks.Length)
			SyncedDisabledEquipmentChunks[i] = Chunks[i];
		else
			SyncedDisabledEquipmentChunks[i] = "";
	}

	SplitStringToChunks(NewDisabledTraitorEquipment, Chunks);
	for (i = 0; i < MAX_DISABLED_EQUIP_CHUNKS; ++i)
	{
		if (i < Chunks.Length)
			SyncedDisabledTraitorEquipmentChunks[i] = Chunks[i];
		else
			SyncedDisabledTraitorEquipmentChunks[i] = "";
	}

	bSyncedDisabledCacheBuilt = false;

	if (DisabledEquipmentSyncVersion == 255)
		DisabledEquipmentSyncVersion = 1;
	else
		DisabledEquipmentSyncVersion++;
}

function SetSyncedPendingDisabledEquipment(string NewDisabledEquipment, string NewDisabledTraitorEquipment)
{
	local array<string> Chunks;
	local int i;

	SplitStringToChunks(NewDisabledEquipment, Chunks);
	for (i = 0; i < MAX_DISABLED_EQUIP_CHUNKS; ++i)
	{
		if (i < Chunks.Length)
			SyncedPendingDisabledEquipmentChunks[i] = Chunks[i];
		else
			SyncedPendingDisabledEquipmentChunks[i] = "";
	}

	SplitStringToChunks(NewDisabledTraitorEquipment, Chunks);
	for (i = 0; i < MAX_DISABLED_EQUIP_CHUNKS; ++i)
	{
		if (i < Chunks.Length)
			SyncedPendingDisabledTraitorEquipmentChunks[i] = Chunks[i];
		else
			SyncedPendingDisabledTraitorEquipmentChunks[i] = "";
	}

	if (PendingDisabledEquipmentSyncVersion == 255)
		PendingDisabledEquipmentSyncVersion = 1;
	else
		PendingDisabledEquipmentSyncVersion++;
}

simulated function bool HasSyncedDisabledEquipment()
{
	return DisabledEquipmentSyncVersion != 0;
}

simulated function bool HasSyncedPendingDisabledEquipment()
{
	return PendingDisabledEquipmentSyncVersion != 0;
}

simulated function string GetSyncedDisabledEquipment()
{
	local int i;
	local string Result;

	for (i = 0; i < MAX_DISABLED_EQUIP_CHUNKS; ++i)
	{
		if (SyncedDisabledEquipmentChunks[i] != "")
			Result = Result $ SyncedDisabledEquipmentChunks[i];
	}

	return Result;
}

simulated function string GetSyncedDisabledTraitorEquipment()
{
	local int i;
	local string Result;

	for (i = 0; i < MAX_DISABLED_EQUIP_CHUNKS; ++i)
	{
		if (SyncedDisabledTraitorEquipmentChunks[i] != "")
			Result = Result $ SyncedDisabledTraitorEquipmentChunks[i];
	}

	return Result;
}

simulated function string GetSyncedPendingDisabledEquipment()
{
	local int i;
	local string Result;

	for (i = 0; i < MAX_DISABLED_EQUIP_CHUNKS; ++i)
	{
		if (SyncedPendingDisabledEquipmentChunks[i] != "")
			Result = Result $ SyncedPendingDisabledEquipmentChunks[i];
	}

	return Result;
}

simulated function string GetSyncedPendingDisabledTraitorEquipment()
{
	local int i;
	local string Result;

	for (i = 0; i < MAX_DISABLED_EQUIP_CHUNKS; ++i)
	{
		if (SyncedPendingDisabledTraitorEquipmentChunks[i] != "")
			Result = Result $ SyncedPendingDisabledTraitorEquipmentChunks[i];
	}

	return Result;
}

simulated private function ParseDisabledEquipmentList(string ClassListString, out array<class> TargetList)
{
	local array<string> SplitString;
	local class LoadedClass;
	local int i;

	TargetList.Length = 0;
	Split(ClassListString, ",", SplitString);
	for (i = 0; i < SplitString.Length; ++i)
	{
		if (SplitString[i] != "")
		{
			LoadedClass = class<Equipment>(DynamicLoadObject(SplitString[i], class'Class'));
			if (LoadedClass != None)
				TargetList[TargetList.Length] = LoadedClass;
		}
	}
}

simulated function bool IsEquipmentDisabled(class EquipmentClass, optional bool bIsTraitor)
{
	local int i;
	local string OfficerList;
	local string TraitorList;

	if (EquipmentClass == None)
		return false;

	OfficerList = GetSyncedDisabledEquipment();
	TraitorList = GetSyncedDisabledTraitorEquipment();

	if (!bSyncedDisabledCacheBuilt ||
		CachedSyncedDisabledEquipmentStr != OfficerList ||
		CachedSyncedDisabledTraitorEquipmentStr != TraitorList)
	{
		ParseDisabledEquipmentList(OfficerList, CachedSyncedDisabledEquipment);
		ParseDisabledEquipmentList(TraitorList, CachedSyncedDisabledTraitorEquipment);
		CachedSyncedDisabledEquipmentStr = OfficerList;
		CachedSyncedDisabledTraitorEquipmentStr = TraitorList;
		bSyncedDisabledCacheBuilt = true;
	}

	if (bIsTraitor)
	{
		for (i = 0; i < CachedSyncedDisabledTraitorEquipment.Length; ++i)
		{
			if (CachedSyncedDisabledTraitorEquipment[i] == EquipmentClass)
				return true;
		}
	}
	else
	{
		for (i = 0; i < CachedSyncedDisabledEquipment.Length; ++i)
		{
			if (CachedSyncedDisabledEquipment[i] == EquipmentClass)
				return true;
		}
	}

	return false;
}

///////////////////////////////////////////////////////////////////////////////

defaultproperties
{
	bNetNotify = true
}

///////////////////////////////////////////////////////////////////////////////
