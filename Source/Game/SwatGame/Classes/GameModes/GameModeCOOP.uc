class GameModeCOOP extends GameModeMPBase implements IInterested_GameEvent_MissionCompleted, IInterested_GameEvent_MissionFailed;

var private bool bMissionCompleted;
var private bool bTeamsLocked;
var private array<SwatGamePlayerController> PlayersTeamLocked;

// Suspect Mode configuration & tracking
var config float SuspectRespawnTime;
var private array<SwatEnemy> ControlledEnemies;
var private array<SwatGamePlayerController> ControllingPlayers;

function OnMissionEnded()
{
    Super.OnMissionEnded();
    SGI.gameEvents.MissionFailed.UnRegister(self);
    SGI.gameEvents.MissionCompleted.UnRegister(self);
    SGI.gameEvents.PlayerDied.UnRegister(self);
    ControlledEnemies.Remove(0, ControlledEnemies.Length);
    ControllingPlayers.Remove(0, ControllingPlayers.Length);
}

function OnMissionCompleted()
{
    bMissionCompleted = true;
}

function OnMissionFailed()
{
    bMissionCompleted = false;
}

function EndGame()
{
    if( bMissionCompleted )
        NetRoundFinished( SRO_COOPCompleted );
    else
        NetRoundFinished( SRO_COOPFailed );
}


function Initialize()
{
	mplog( "Initialize() in GameModeCOOP." );
    Super.Initialize();

    SGI.gameEvents.MissionCompleted.Register(self);
    SGI.gameEvents.MissionFailed.Register(self);
    SGI.gameEvents.PlayerDied.Register(self);
}

// This is meant to do things like select which player has which voice set
function AssignPlayerRoles()
{
	local ServerSettings Settings;

	Settings = ServerSettings(Level.CurrentServerSettings);

	if (Settings != None && Settings.bNoLeaders)
	{
		// Ensure there are no leaders
		ClearLeader(NetTeam(SGI.GameReplicationInfo.Teams[0]));
		ClearLeader(NetTeam(SGI.GameReplicationInfo.Teams[2]));
	}
	else
	{
		// select leaders if needed

		if (GetLeader(NetTeam(SGI.GameReplicationInfo.Teams[0])) == None)
			SelectLeader(NetTeam(SGI.GameReplicationInfo.Teams[0]));

		if (GetLeader(NetTeam(SGI.GameReplicationInfo.Teams[2])) == None)
			SelectLeader(NetTeam(SGI.GameReplicationInfo.Teams[2]));
	}
}

// return a start point from the selected entry spawn cluster
function SwatMPStartPoint FindNetPlayerStart( Controller Player )
{
    return Super.FindNetPlayerStart( Player );
}

// not used in COOP
function NetRoundTimeRemaining( int TimeRemaining )
{
    //coop mid-game is untimed
    if( SwatRepo(Level.GetRepo()).GuiConfig.SwatGameState == GAMESTATE_MidGame )
        TimeRemaining = 0;

    Super.NetRoundTimeRemaining( TimeRemaining );
}

// not used in COOP
function NetRoundTimerExpired() {}

// not used in COOP
function SetSuspectsSpawnCluster( name NewSuspectsSpawnCluster ) {}

// not used in COOP
function RespawnAll() {}

//called when a player joins a team
// not used in COOP
function PlayerJoinedTeam( SwatGamePlayerController Player, NetTeam OldTeam, NetTeam CurrentTeam )
{
	Super.PlayerJoinedTeam(Player, OldTeam, CurrentTeam);

	// don't reselect leaders before the game has started
	if (SwatRepo(Level.GetRepo()).GuiConfig.SwatGameState != GAMESTATE_MidGame)
		return;

	// if player was a leader, demote him
	if (SwatPlayerReplicationInfo(Player.PlayerReplicationInfo).IsLeader)
	{
		SwatPlayerReplicationInfo(Player.PlayerReplicationInfo).IsLeader = false;
	}

	// if player's old team has no leader, then reselect leader (officers only, not Suspects)
	if (OldTeam != None && OldTeam.GetTeamNumber() != 1 && GetLeader(OldTeam) == None)
		SelectLeader(OldTeam);

	// if player's new team has no leader, then reselect leader (officers only, not Suspects)
	if (CurrentTeam != None && CurrentTeam.GetTeamNumber() != 1 && GetLeader(CurrentTeam) == None)
		SelectLeader(CurrentTeam);
}

function SwatGamePlayerController GetLeader( NetTeam Team )
{
    local Controller Controller;
    local SwatGamePlayerController SwatController;

	for ( Controller = SGI.Level.ControllerList; Controller != None; Controller = Controller.NextController )
	{
        SwatController = SwatGamePlayerController(Controller);
        if (SwatController != None)
        {
            if (SwatController.PlayerReplicationInfo.Team == Team && SwatPlayerReplicationInfo(SwatController.PlayerReplicationInfo).IsLeader)
				return SwatController;
        }
	}

	return None;
}

// gets a random leader for a team
function SwatGamePlayerController GetRandomLeader(NetTeam Team)
{
    local Controller Controller;
    local SwatGamePlayerController SwatController;
	local Array<SwatGamePlayerController> Choices;

	// get potential list of leaders
	for ( Controller = SGI.Level.ControllerList; Controller != None; Controller = Controller.NextController )
	{
        SwatController = SwatGamePlayerController(Controller);
        if (SwatController != None)
        {
            if (SwatController.PlayerReplicationInfo.Team == Team &&
				!SwatPlayerReplicationInfo(SwatController.PlayerReplicationInfo).IsLeader)
			{
				// only allow leader set midgame if player is not dead or spectating
				if (SwatRepo(Level.GetRepo()).GuiConfig.SwatGameState != GAMESTATE_MidGame
					|| (SwatController.Pawn != None && SwatController.Pawn.Health > 0))
					Choices[Choices.Length] = SwatController;
			}
        }
	}

	if (Choices.Length > 0)
	{
		return Choices[RandRange(0, Choices.Length - 1)];
	}
	else
	{
		return None;
	}
}

// finds the best leader for a team
function SwatGamePlayerController FindBestLeader(NetTeam Team)
{
	return GetRandomLeader(Team);
}

// removes leader flags for a team
// returns the old leader
function SwatGamePlayerController ClearLeader(NetTeam Team)
{
    local Controller Controller;
    local SwatGamePlayerController SwatController;
    local SwatGamePlayerController OldLeader;

	for ( Controller = SGI.Level.ControllerList; Controller != None; Controller = Controller.NextController )
	{
        SwatController = SwatGamePlayerController(Controller);
        if (SwatController != None)
        {
            if (SwatController.PlayerReplicationInfo.Team == Team)
			{
				if (SwatPlayerReplicationInfo(SwatController.PlayerReplicationInfo).IsLeader)
				{
					OldLeader = SwatController;
					SwatPlayerReplicationInfo(SwatController.PlayerReplicationInfo).IsLeader = false;
				}
			}
        }
	}

	return OldLeader;
}

// chooses a leader for the given team
function SelectLeader(NetTeam Team)
{
	SetLeader(Team, FindBestLeader(Team));
}

function SetLeader(NetTeam Team, SwatGamePlayerController SwatController)
{
	local SwatGamePlayerController OldLeader;
	local ServerSettings Settings;

	Settings = ServerSettings(Level.CurrentServerSettings);

	if (Settings != None && Settings.bNoLeaders)
		return;

	OldLeader = ClearLeader(Team);

	if (SwatController != None)
	{
		SwatPlayerReplicationInfo(SwatController.PlayerReplicationInfo).IsLeader = true;

		// broadcast new leader message to players
		if (OldLeader != SwatController)
		{
			log("GameModeCOOP::SelectLeader - selected"@SwatController.PlayerReplicationInfo.PlayerName@"as leader.");
			SGI.Broadcast(None, Team.ColorizeName(SwatController.PlayerReplicationInfo.PlayerName), 'CoopLeaderPromoted');
		}
	}
}

// Override in derived class.
function bool ValidSpawnClusterForMode( SwatMPStartCluster theCluster )
{
    //only swat spawns allowed in coop
    return theCluster.ClusterTeam == MPT_Swat;
}

// Override in derived classes
function bool ClusterPointValidForRoundStart( SwatMPStartCluster thePoint )
{
    return true;
}

function SetStartClustersForRoundStart()
{
    local int i;
    local SwatMPStartCluster ClusterPoint;

 	if (Level.GetEngine().EnableDevTools)
	    log( self$"---GameModeMPBase::SetStartClustersForRoundStart()." );

	// Cluster.IsPrimary/SecondaryEntryPoint

    // If we're switching levels, we don't need to bother figuring out which
    // cluster is farthest away from enemies; we can just pick any of the
    // clusters. If we're respawning during a round, we should do the enemy
    // proximity test.

	// Coop modification -- team 0 starts at primary points, team 1 at secondary points

    for ( i = 0; i < 2; ++i )
    {
        // Set CurrentStartCluster to a StartCluster assigned to this team.
        HighestPointUsed[i] = -1;
        foreach AllActors( class'SwatMPStartCluster', ClusterPoint )
        {
		 	if (Level.GetEngine().EnableDevTools)
				mplog( "...Examining cluster: "$ClusterPoint );

            if ( (ClusterPoint.IsPrimaryEntryPoint && i == 0)
                 || (ClusterPoint.IsSecondaryEntryPoint && i == 1) )
            {
                if ( ClusterPointValidForRoundStart( ClusterPoint ) )
                {
 					if (Level.GetEngine().EnableDevTools)
						log( "......setting CurrentStartCluster to "$ClusterPoint );

					CurrentStartCluster[i] = ClusterPoint;
					break;
				}
			}
		}
	}
}

// you can change teams in new coop without dying
function bool ShouldKillOnChangeTeam()
{
	return false;
}

// new coop requires three teams -- red, blue and suspects
function SetupTeams(GameReplicationInfo GRI)
{
    GRI.Teams[0] = Spawn(class'NetTeamCoopBlue');
    GRI.Teams[1] = Spawn(class'NetTeamCoopSuspects');
	GRI.Teams[2] = Spawn(class'NetTeamCoopRed');
}

function SwitchTeamErrorState CanSwitchTeams(TeamInfo NewTeam, SwatGamePlayerController Player)
{
	local ServerSettings Settings;
	local int i;

	Settings = ServerSettings(Level.CurrentServerSettings);
	if(bTeamsLocked)
	{
		return SwitchTeamErrorState.TeamSwitch_TeamsLocked;
	}

	if(Settings.bForceTeamMax)
	{
		if(NewTeam.Size >= Settings.TeamForcedMax)
		{
			return SwitchTeamErrorState.TeamSwitch_Max;
		}
	}
	if(Settings.bForceTeamBalance)
	{
		// Only enforce Blue/Red balance between officer elements; Suspect is opt-in
		if(NetTeam(NewTeam) != None && NetTeam(NewTeam).GetTeamNumber() != 1
			&& NetTeam(Player.PlayerReplicationInfo.Team) != None
			&& NetTeam(Player.PlayerReplicationInfo.Team).GetTeamNumber() != 1)
		{
			if(Player.PlayerReplicationInfo.Team.Size < NewTeam.Size)
			{
				return SwitchTeamErrorState.TeamSwitch_TeamsBalance;
			}
		}
	}

	for(i = 0; i < PlayersTeamLocked.Length; i++)
	{
		if(PlayersTeamLocked[i] == Player)
		{
			return SwitchTeamErrorState.TeamSwitch_PlayerLocked;
		}
	}

	return SwitchTeamErrorState.TeamSwitch_OK;
}

function bool AreTeamsLocked()
{
	return bTeamsLocked;
}

function bool IsPlayerTeamLocked(SwatGamePlayerController Player)
{
	local int i;

	for(i = 0; i < PlayersTeamLocked.Length; i++)
	{
		if(PlayersTeamLocked[i] == Player)
		{
			return true;
		}
	}

	return false;
}

function bool ToggleTeamLock()
{
	bTeamsLocked = !bTeamsLocked;
	return bTeamsLocked;
}

function bool TogglePlayerTeamLock(SwatGamePlayerController P)
{
	local int i;

	// Check to see if the player is already on our list of locked players
	for(i = 0; i < PlayersTeamLocked.Length; i++)
	{
		if(PlayersTeamLocked[i] == P)
		{
			PlayersTeamLocked.Remove(i, 1);
			return false;
		}
	}

	// Go ahead and add it, then.
	PlayersTeamLocked[PlayersTeamLocked.Length] = P;
	return true;
}

// OnPlayerDied -- must reselect leader if leader dies
function OnPlayerDied( PlayerController player, Controller killer )
{
	Super.OnPlayerDied(player, killer);

	if (player != None && player.PlayerReplicationInfo != None
		&& NetTeam(player.PlayerReplicationInfo.Team) != None
		&& NetTeam(player.PlayerReplicationInfo.Team).GetTeamNumber() != 1
		&& SwatPlayerReplicationInfo(player.PlayerReplicationInfo).IsLeader)
	{
		SelectLeader(NetTeam(player.PlayerReplicationInfo.Team));
	}
}

///////////////////////////////////////////////////////////////////////////////
// Suspect Mode helpers

static function bool IsSuspectTeam(TeamInfo Team)
{
	return (NetTeam(Team) != None && NetTeam(Team).GetTeamNumber() == 1);
}

static function bool IsSuspectController(Controller C)
{
	return (C != None && C.PlayerReplicationInfo != None && IsSuspectTeam(C.PlayerReplicationInfo.Team));
}

function float GetSuspectRespawnTime()
{
	if (SuspectRespawnTime > 0.0)
	{
		return SuspectRespawnTime;
	}
	return 30.0;
}

function bool IsEnemyControlled(SwatEnemy Enemy)
{
	local int i;

	if (Enemy == None)
	{
		return false;
	}

	for (i = 0; i < ControlledEnemies.Length; ++i)
	{
		if (ControlledEnemies[i] == Enemy)
		{
			return true;
		}
	}

	return false;
}

function RegisterControlledSuspect(SwatEnemy Enemy, SwatGamePlayerController PC)
{
	local int i;

	if (Enemy == None)
	{
		return;
	}

	for (i = 0; i < ControlledEnemies.Length; ++i)
	{
		if (ControlledEnemies[i] == Enemy)
		{
			ControllingPlayers[i] = PC;
			return;
		}
	}

	ControlledEnemies[ControlledEnemies.Length] = Enemy;
	ControllingPlayers[ControllingPlayers.Length] = PC;
}

function UnregisterControlledSuspect(SwatEnemy Enemy)
{
	local int i;

	if (Enemy == None)
	{
		return;
	}

	for (i = ControlledEnemies.Length - 1; i >= 0; --i)
	{
		if (ControlledEnemies[i] == Enemy || ControlledEnemies[i] == None)
		{
			ControlledEnemies.Remove(i, 1);
			if (i < ControllingPlayers.Length)
			{
				ControllingPlayers.Remove(i, 1);
			}
		}
	}
}

function bool HasEligibleGun(SwatEnemy Enemy)
{
	local HandheldEquipment Primary;
	local HandheldEquipment Backup;

	if (Enemy == None)
	{
		return false;
	}

	Primary = Enemy.GetPrimaryWeapon();
	if (Primary != None && Primary.IsA('FiredWeapon') && !Primary.IsA('NoWeapon'))
	{
		return true;
	}

	Backup = Enemy.GetBackupWeapon();
	if (Backup != None && Backup.IsA('FiredWeapon') && !Backup.IsA('NoWeapon'))
	{
		return true;
	}

	return false;
}

function bool IsEnemyEligibleForTakeover(SwatEnemy Enemy)
{
	if (Enemy == None || Enemy.bDeleteMe || Enemy.bHidden)
	{
		return false;
	}

	if (!Enemy.IsConscious() || Enemy.IsIncapacitated() || Enemy.IsArrested() || Enemy.IsBeingArrestedNow() || Enemy.IsCompliant())
	{
		return false;
	}

	if (IsEnemyControlled(Enemy))
	{
		return false;
	}

	return HasEligibleGun(Enemy);
}

function GetEligibleSuspects(out array<SwatEnemy> OutSuspects)
{
	local Pawn PawnIter;
	local SwatEnemy Enemy;

	OutSuspects.Remove(0, OutSuspects.Length);

	for (PawnIter = Level.pawnList; PawnIter != None; PawnIter = PawnIter.nextPawn)
	{
		Enemy = SwatEnemy(PawnIter);
		if (Enemy != None && IsEnemyEligibleForTakeover(Enemy))
		{
			OutSuspects[OutSuspects.Length] = Enemy;
		}
	}
}

function bool HasAnyEligibleSuspects()
{
	local Pawn PawnIter;
	local SwatEnemy Enemy;

	for (PawnIter = Level.pawnList; PawnIter != None; PawnIter = PawnIter.nextPawn)
	{
		Enemy = SwatEnemy(PawnIter);
		if (Enemy != None && IsEnemyEligibleForTakeover(Enemy))
		{
			return true;
		}
	}

	return false;
}

// Returns all living, unarrested suspects that can be followed on camera when no controllable suspects are free
// (player-controlled NetPlayerCoopSuspects first, then any remaining living unarrested AI SwatEnemy)
function GetSpectatableSuspects(out array<Pawn> OutSuspects)
{
	local Pawn PawnIter;
	local NetPlayerCoopSuspects PlayerSuspect;
	local SwatEnemy Enemy;

	OutSuspects.Remove(0, OutSuspects.Length);

	// 1. Living, unarrested player-controlled suspects
	for (PawnIter = Level.pawnList; PawnIter != None; PawnIter = PawnIter.nextPawn)
	{
		PlayerSuspect = NetPlayerCoopSuspects(PawnIter);
		if (PlayerSuspect != None
			&& !PlayerSuspect.bDeleteMe
			&& !PlayerSuspect.bHidden
			&& PlayerSuspect.Health > 0
			&& !PlayerSuspect.IsIncapacitated()
			&& !PlayerSuspect.IsArrested())
		{
			OutSuspects[OutSuspects.Length] = PlayerSuspect;
		}
	}

	// 2. Any living, unarrested AI suspects (e.g. unarmed or surrendering before being cuffed)
	for (PawnIter = Level.pawnList; PawnIter != None; PawnIter = PawnIter.nextPawn)
	{
		Enemy = SwatEnemy(PawnIter);
		if (Enemy != None
			&& !Enemy.bDeleteMe
			&& !Enemy.bHidden
			&& Enemy.IsConscious()
			&& !Enemy.IsIncapacitated()
			&& !Enemy.IsArrested()
			&& !IsEnemyControlled(Enemy))
		{
			OutSuspects[OutSuspects.Length] = Enemy;
		}
	}
}

function bool HasAnyAliveSuspects()
{
	local array<Pawn> Spectatable;

	if (HasAnyEligibleSuspects())
	{
		return true;
	}

	GetSpectatableSuspects(Spectatable);
	return (Spectatable.Length > 0);
}

defaultproperties
{
	SuspectRespawnTime=30.0
}
