class ServerSettings extends Engine.ReplicationInfo
    config(SwatGuiState)
	dependsOn(SwatAdmin);

import enum EEntryType from SwatStartPointBase;
import enum EMPMode from Engine.Repo;
import enum AdminPermissions from SwatAdmin;

const MAX_MAPS = 40;
const MAX_DISABLED_EQUIPMENT_CHUNKS = 20;
const DISABLED_EQUIPMENT_CHUNK_SIZE = 200;
var(ServerSettings) config String         Maps[MAX_MAPS];
var(ServerSettings) config int            NumMaps;

var(ServerSettings) config EMPMode        GameType "What game type the server is running";
var(ServerSettings) config int            MapIndex "What map is currently being used";
var(ServerSettings) config int            NumRounds "How many rounds to play per map";
var(ServerSettings) config int            MaxPlayers "Maximum number of players allowed on this server";
var(ServerSettings) config int            RoundNumber "What is the current round number";
var(ServerSettings) config bool           bUseRoundStartTimer "Whether to have a round timer at the start of the level";
var(ServerSettings) config int            PostGameTimeLimit "Time between the end of the round and server loading the next level";
var(ServerSettings) config bool           bUseRoundEndTimer "Whether to have a round timer at the end of the level";
var(ServerSettings) config int            MPMissionReadyTime "Time (in seconds) for players to ready themselves in between rounds in a MP game";
var(ServerSettings) config bool           bShowTeammateNames "If true, will display teammates names";
var(ServerSettings) config bool           Unused "Not used.";
var(ServerSettings) config bool           bAllowReferendums "If true, allow players to start referendums";
var(ServerSettings) config bool           bNoRespawn "If true, the server will not respawn players";
var(ServerSettings) config bool           bQuickRoundReset "If true, the server will perform a quick reset in between rounds on the same map; if false, the server will do a full SwitchLevel between rounds";
var(ServerSettings) config float          FriendlyFireAmount "The damage modifier for friendly fire [0...1]";
var(ServerSettings) config string         DisabledEquipment "Equipment that is disabled on the server";
var(ServerSettings) config string         DisabledTraitorEquipment "Equipment that is disabled on the server for traitors";
var(ServerSettings) config string         DisabledEquipmentChunks[MAX_DISABLED_EQUIPMENT_CHUNKS];
var(ServerSettings) config string         DisabledTraitorEquipmentChunks[MAX_DISABLED_EQUIPMENT_CHUNKS];
var(ServerSettings) config float          CampaignCOOP "Contains Campaign CO-OP settings (bitpacked)";
var(ServerSettings) config int            AdditionalRespawnTime "Time (in seconds) added to the delay time between respawn waves.";
var(ServerSettings) config bool           bNoLeaders "If true, new 'leader' functionality in SWAT 4 expansion is disabled.";
var(ServerSettings) config bool           bNoKillMessages "If true, incapacitation/kill/death/arrest messages will not show in the chat.";
var(ServerSettings) config bool           bEnableSnipers "Enable snipers?";

var(ServerSettings) config String         ServerName "Name of the server for display purposes";
var(ServerSettings) localized config String DefaultServerName "Default name of the server for display purposes";
var                 config String         Password "Password for the server for authenticating users";
var(ServerSettings) config bool           bPassworded "If true, the server is passworded";
var(ServerSettings) config bool           bLAN "If true, the server is hosted only over the LAN (not internet)";

var(ServerSettings)        bool           bDirty;

// Team settings
var(ServerSettings) config bool				bForceTeamBalance "If true, the teams cannot be intentionally unbalanced.";
var(ServerSettings) config bool				bForceTeamMax "If true, all teams have a forced maximum amount";
var(ServerSettings) config int				TeamForcedMax "If bForceTeamMax, the maximum number of players that can be on a team.";

// Cached stuff
var private array<class> CachedDisabledEquipment;
var private array<class> CachedDisabledTraitorEquipment;
var private bool CacheBuilt;

// v7
var(ServerSettings) config bool						bIsQMM;
var(ServerSettings) config CustomScenario			QMMScenario;
var(ServerSettings) config bool						QMMUseCustomBriefing;
var(ServerSettings) config string					QMMCustomBriefing;
var(ServerSettings) config string					QMMScenarioQueue[MAX_MAPS];
var(ServerSettings) config string					QMMPackQueue[MAX_MAPS];

///////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////

replication
{
	reliable if ( bNetDirty && (Role == ROLE_Authority) )
		GameType, Maps, NumMaps, MapIndex, NumRounds,
        MaxPlayers, RoundNumber, bUseRoundStartTimer, PostGameTimeLimit,
        bUseRoundEndTimer, MPMissionReadyTime, bShowTeammateNames, Unused, bAllowReferendums, bNoRespawn,
        bQuickRoundReset, FriendlyFireAmount,
        ServerName, Password, bPassworded, bLAN, AdditionalRespawnTime, CampaignCOOP,
		bNoLeaders, bNoKillMessages, bEnableSnipers,
		bIsQMM, QMMUseCustomBriefing, QMMCustomBriefing, QMMScenario;
}

///////////////////////////////////////////////////////////////////////////////
// Initialize the Server settings - load the map list for the game type
///////////////////////////////////////////////////////////////////////////////

function PreBeginPlay()
{
    Super.PreBeginPlay();

    LoadDisabledEquipmentFromChunks();
    LoadMapListForGameType();

	if (ServerName == "")
		ServerName = DefaultServerName;
}

///////////////////////////////////////////////////////////////////////////////
// Set the ServerSettings on the server
///////////////////////////////////////////////////////////////////////////////

function SetAdminServerSettings( PlayerController PC,
                            String newServerName,
                            String newPassword,
                            bool newbPassworded,
                            bool newbLAN )
{
log( self$"::SetAdminServerSettings( "$PC$", ServerName="$newServerName$", Password="$newPassword$", bPassworded="$newbPassworded$", bLAN="$newbLAN$" )" );
	if(Level.Game.IsA('SwatGameInfo') &&
		!SwatGameInfo(Level.Game).Admin.ActionAllowed(PC, AdminPermissions.Permission_ChangeSettings))
	{
		log("Couldn't set admin settings: not an admin");
        return;
	}

    ServerName = newServerName;
    Password = newPassword;
    bPassworded = newbPassworded;
    bLAN = newbLAN;
}

function SetQMMSettings(CustomScenario NewScenario, CustomScenarioPack Pack, bool IsCampaignCOOP, int CampaignCOOPIndex)
{
	local int i;

	log("SetQMMSettings: DisabledEquipment was "$DisabledEquipment);

	QMMScenario = NewScenario;
	if(QMMScenario != None && Pack != None)
	{
		// We need to append some things to the list of disabled equipment
		bIsQMM = true;

		// First, disable the equipment that is in the pack
		if(IsCampaignCOOP)
		{
			for(i = 0; i < Pack.DisabledEquipment.Length; i++)
			{
				DisabledEquipment = DisabledEquipment $ string(Pack.DisabledEquipment[i]) $ ",";
			}

			// Then disable the equipment that is locked
			for(i = CampaignCOOPIndex + 1; i < Pack.FirstEquipmentUnlocks.Length; i++)
			{
				if(Pack.FirstEquipmentUnlocks[i] != None)
				{
					DisabledEquipment = DisabledEquipment $ string(Pack.FirstEquipmentUnlocks[i]) $ ",";
				}
			}

			for(i = CampaignCOOPIndex + 1; i < Pack.SecondEquipmentUnlocks.Length; i++)
			{
				if(Pack.SecondEquipmentUnlocks[i] != None)
				{
					DisabledEquipment = DisabledEquipment $ string(Pack.SecondEquipmentUnlocks[i]) $ ",";
				}
			}
		}

		QMMUseCustomBriefing = QMMScenario.UseCustomBriefing;
		QMMCustomBriefing = QMMScenario.GetCustomScenarioBriefing();
	}
	else
	{
		bIsQMM = false;
	}

	log("SetQMMSettings: New DisabledEquipment is '"$DisabledEquipment$"'");
	log("SetQMMSettings: New bIsQMM is "$bIsQMM);
	CacheBuilt = false;
	SyncChunksFromStrings();
	SaveConfig();
	SyncDisabledEquipmentToGRI();
}

static function SplitEquipmentListToChunks(string Source, out array<string> OutChunks)
{
	local array<string> RawTokens;
	local array<string> CleanTokens;
	local string CurrentChunk;
	local string Token;
	local int i;

	OutChunks.Length = 0;
	if (Source == "")
		return;

	Split(Source, ",", RawTokens);
	for (i = 0; i < RawTokens.Length; ++i)
	{
		if (RawTokens[i] != "")
			CleanTokens[CleanTokens.Length] = RawTokens[i];
	}

	for (i = 0; i < CleanTokens.Length; ++i)
	{
		Token = CleanTokens[i];
		if (i < CleanTokens.Length - 1)
			Token = Token $ ",";

		if (CurrentChunk != "" && Len(CurrentChunk) + Len(Token) > DISABLED_EQUIPMENT_CHUNK_SIZE)
		{
			if (OutChunks.Length < MAX_DISABLED_EQUIPMENT_CHUNKS)
				OutChunks[OutChunks.Length] = CurrentChunk;
			CurrentChunk = "";
		}

		CurrentChunk = CurrentChunk $ Token;
	}

	if (CurrentChunk != "" && OutChunks.Length < MAX_DISABLED_EQUIPMENT_CHUNKS)
		OutChunks[OutChunks.Length] = CurrentChunk;
}

private function LoadDisabledEquipmentFromChunks()
{
	local string Rebuilt;
	local int i;

	Rebuilt = "";
	for (i = 0; i < MAX_DISABLED_EQUIPMENT_CHUNKS; ++i)
	{
		if (DisabledEquipmentChunks[i] != "")
			Rebuilt = Rebuilt $ DisabledEquipmentChunks[i];
	}
	if (Rebuilt != "")
		DisabledEquipment = Rebuilt;

	Rebuilt = "";
	for (i = 0; i < MAX_DISABLED_EQUIPMENT_CHUNKS; ++i)
	{
		if (DisabledTraitorEquipmentChunks[i] != "")
			Rebuilt = Rebuilt $ DisabledTraitorEquipmentChunks[i];
	}
	if (Rebuilt != "")
		DisabledTraitorEquipment = Rebuilt;
}

private function SyncChunksFromStrings()
{
	local array<string> Chunks;
	local int i;

	SplitEquipmentListToChunks(DisabledEquipment, Chunks);
	for (i = 0; i < MAX_DISABLED_EQUIPMENT_CHUNKS; ++i)
	{
		if (i < Chunks.Length)
			DisabledEquipmentChunks[i] = Chunks[i];
		else
			DisabledEquipmentChunks[i] = "";
	}

	SplitEquipmentListToChunks(DisabledTraitorEquipment, Chunks);
	for (i = 0; i < MAX_DISABLED_EQUIPMENT_CHUNKS; ++i)
	{
		if (i < Chunks.Length)
			DisabledTraitorEquipmentChunks[i] = Chunks[i];
		else
			DisabledTraitorEquipmentChunks[i] = "";
	}
}

private function SyncDisabledEquipmentToGRI()
{
	local SwatGameReplicationInfo SGRI;

	if(Role != ROLE_Authority || Level.Game == None)
		return;

	SGRI = SwatGameReplicationInfo(Level.Game.GameReplicationInfo);
	if(SGRI == None)
		return;

	if(self == Level.CurrentServerSettings)
		SGRI.SetSyncedDisabledEquipment(DisabledEquipment, DisabledTraitorEquipment);
	else if(self == Level.PendingServerSettings)
		SGRI.SetSyncedPendingDisabledEquipment(DisabledEquipment, DisabledTraitorEquipment);
}

function SetTraitorDisabledEquipment(PlayerController PC, string newDisabledTraitorEquipment, optional bool bSaveConfig)
{
	if(Level.Game.IsA('SwatGameInfo') && PC != None &&
		!SwatGameInfo(Level.Game).Admin.ActionAllowed(PC, AdminPermissions.Permission_ChangeSettings))
	{
		return;
	}

	DisabledTraitorEquipment = newDisabledTraitorEquipment;
	CacheBuilt = false;
	SyncChunksFromStrings();

	if(bSaveConfig)
	{
		SaveConfig();
	}

	SyncDisabledEquipmentToGRI();
}

private function FinalizeDisabledEquipmentUpdate(bool bSaveConfig)
{
	SyncChunksFromStrings();
	if(bSaveConfig)
		SaveConfig();
	SyncDisabledEquipmentToGRI();
}

private function AppendToEquipmentList(out string TargetList, string Chunk)
{
	if(Chunk == "")
		return;
	if(Len(TargetList) + Len(Chunk) > 4500)
		return;

	if(TargetList != "" && Right(TargetList, 1) != "," && Left(Chunk, 1) != ",")
		TargetList = TargetList $ ",";
	TargetList = TargetList $ Chunk;
}

function ClearDisabledEquipment(PlayerController PC, bool bTraitor, optional bool bFinalize, optional bool bSaveConfig)
{
	if(Level.Game.IsA('SwatGameInfo') && PC != None &&
		!SwatGameInfo(Level.Game).Admin.ActionAllowed(PC, AdminPermissions.Permission_ChangeSettings))
	{
		return;
	}

	if(bTraitor)
		DisabledTraitorEquipment = "";
	else
		DisabledEquipment = "";

	CacheBuilt = false;

	if(bFinalize)
		FinalizeDisabledEquipmentUpdate(bSaveConfig);
}

function AppendDisabledEquipmentChunk(PlayerController PC, string Chunk, bool bTraitor, optional bool bFinalize, optional bool bSaveConfig)
{
	if(Level.Game.IsA('SwatGameInfo') && PC != None &&
		!SwatGameInfo(Level.Game).Admin.ActionAllowed(PC, AdminPermissions.Permission_ChangeSettings))
	{
		return;
	}

	if(bTraitor)
		AppendToEquipmentList(DisabledTraitorEquipment, Chunk);
	else
		AppendToEquipmentList(DisabledEquipment, Chunk);

	CacheBuilt = false;

	if(bFinalize)
		FinalizeDisabledEquipmentUpdate(bSaveConfig);
}

function SetServerSettingsNoConfigSave(PlayerController PC,
                            EMPMode newGameType,
                            int newMapIndex,
                            int newNumRounds,
                            int newMaxPlayers,
                            bool newbUseRoundStartTimer,
                            int newPostGameTimeLimit,
                            bool newbUseRoundEndTimer,
                            int newMPMissionReadyTime,
                            bool newbShowTeammateNames,
                            bool newUnused,
							bool newbAllowReferendums,
                            bool newbNoRespawn,
                            bool newbQuickRoundReset,
                            float newFriendlyFireAmount,
                            string newDisabledEquipment,
							float newCampaignCOOP,
							int newAdditionalRespawnTime,
							bool newbNoLeaders,
							bool newbNoKillMessages,
							bool newbEnableSnipers)
{
	GameType = newGameType;
    MapIndex = newMapIndex;
    NumRounds = newNumRounds;
    MaxPlayers = newMaxPlayers;
    bUseRoundStartTimer = newbUseRoundStartTimer;
    PostGameTimeLimit = newPostGameTimeLimit;
    bUseRoundEndTimer = newbUseRoundEndTimer;
    MPMissionReadyTime = newMPMissionReadyTime;
    bShowTeammateNames = newbShowTeammateNames;
    Unused = newUnused;
	bAllowReferendums = newbAllowReferendums;
    bNoRespawn = newbNoRespawn;
    bQuickRoundReset = newbQuickRoundReset;
    FriendlyFireAmount = newFriendlyFireAmount;
    DisabledEquipment = newDisabledEquipment;
    CacheBuilt = false;
	SyncChunksFromStrings();
	CampaignCOOP = newCampaignCOOP;
	AdditionalRespawnTime = newAdditionalRespawnTime;
	bNoLeaders = newbNoLeaders;
	bNoKillMessages = newbNoKillMessages;
	bEnableSnipers = newbEnableSnipers;

    RoundNumber=0;
	SyncDisabledEquipmentToGRI();
}

function SetServerSettings( PlayerController PC,
                            EMPMode newGameType,
                            int newMapIndex,
                            int newNumRounds,
                            int newMaxPlayers,
                            bool newbUseRoundStartTimer,
                            int newPostGameTimeLimit,
                            bool newbUseRoundEndTimer,
                            int newMPMissionReadyTime,
                            bool newbShowTeammateNames,
                            bool newUnused,
							bool newbAllowReferendums,
                            bool newbNoRespawn,
                            bool newbQuickRoundReset,
                            float newFriendlyFireAmount,
                            string newDisabledEquipment,
							float newCampaignCOOP,
							int newAdditionalRespawnTime,
							bool newbNoLeaders,
							bool newbNoKillMessages,
							bool newbEnableSnipers)
{
log( self$"::SetServerSettings( "$PC$", newGameType="$GetEnum(EMPMode,newGameType)$", newMapIndex="$newMapIndex$", newNumRounds="$newNumRounds$", newMaxPlayers="$newMaxPlayers$", newUseRoundStartTimer="$newbUseRoundStartTimer$", newPostGameTimeLimit="$newPostGameTimeLimit$", newUseRoundEndTimer="$newbUseRoundEndTimer$", newMPMissionReadyTime="$newMPMissionReadyTime$", newbShowTeammateNames="$newbShowTeammateNames$", newUnused="$newUnused$", newbAllowReferendums="$newbAllowReferendums$", newbNoRespawn="$newbNoRespawn$", newbQuickRoundReset="$newbQuickRoundReset$", newFriendlyFireAmount="$newFriendlyFireAmount$", newDisabledEquipment="$newDisabledEquipment$", DisabledTraitorEquipment="$DisabledTraitorEquipment$" )" );

	if(Level.Game.IsA('SwatGameInfo') && PC != None &&
		!SwatGameInfo(Level.Game).Admin.ActionAllowed(PC, AdminPermissions.Permission_ChangeSettings))
	{
		return;
	}

	SetServerSettingsNoConfigSave(PC, newGameType, newMapIndex, newNumRounds, newMaxPlayers, newbUseRoundStartTimer,
		newPostGameTimeLimit, newbUseRoundEndTimer, newMPMissionReadyTime, newbShowTeammateNames, newUnused, newbAllowReferendums,
		newbNoRespawn, newbQuickRoundReset, newFriendlyFireAmount, newDisabledEquipment, newCampaignCOOP, newAdditionalRespawnTime,
		newbNoLeaders, newbNoKillMessages, newbEnableSnipers);

log( self$"::SetServerSettings(...) ... saving config" );
    SaveMapListForGameType();
    SaveConfig();


    // notify clients the settings were updated by the admin
	if (PC != None)
		SwatGameInfo(Level.Game).OnServerSettingsUpdated( PC );
}

///////////////////////////////////////////////////////////////////////////////
// Set a map at a specific index on the server
///////////////////////////////////////////////////////////////////////////////

function AddMap( PlayerController PC, string MapName, optional string QMMPackName )
{
	if(Level.Game.IsA('SwatGameInfo'))
	{
		if(!SwatGameInfo(Level.Game).Admin.ActionAllowed(PC, AdminPermissions.Permission_ChangeSettings))
		{
			return;
		}
	}

    if( NumMaps >= MAX_MAPS )
        return;

	if(bIsQMM)
	{
		QMMScenarioQueue[NumMaps] = MapName;
		QMMPackQueue[NumMaps] = QMMPackName;
	}
	else
	{
		Maps[NumMaps] = MapName;
	}


    NumMaps++;
}

function ClearMaps( PlayerController PC )
{
    local int i;

	if(Level.Game.IsA('SwatGameInfo'))
	{
		if(!SwatGameInfo(Level.Game).Admin.ActionAllowed(PC, AdminPermissions.Permission_ChangeSettings))
		{
			return;
		}
	}

    for( i = 0; i < MAX_MAPS; i++ )
    {
        Maps[i] = "";
		QMMScenarioQueue[i] = "";
    }

    NumMaps=0;
}

///////////////////////////////////////////////////////////////////////////////
// Set the settings to bDirty - basically ensures a fresh reset for next round
///////////////////////////////////////////////////////////////////////////////

function SetDirty( PlayerController PC )
{
	if(Level.Game.IsA('SwatGameInfo'))
	{
		if(!SwatGameInfo(Level.Game).Admin.ActionAllowed(PC, AdminPermissions.Permission_ChangeSettings))
		{
			return;
		}
	}

	CacheBuilt = false;
    bDirty = true;
}

function MapChangingByVote(EMPMode VotedGameType)
{
	if (GameType == VotedGameType)
		return;

	GameType = VotedGameType;

	LoadMapListForGameType();

	MapIndex = 0;

	SaveConfig();
}

///////////////////////////////////////////////////////////////////////////////
// Save/Load Maplist utilities
///////////////////////////////////////////////////////////////////////////////

private function SaveMapListForGameType()
{
    local MapRotation MapRotation;
    local int i;

    MapRotation = SwatRepo(Level.GetRepo()).GuiConfig.MapList[GameType];

    for( i = 0; i < MAX_MAPS; i++ )
    {
        MapRotation.Maps[i] = Maps[i];
    }

    MapRotation.SaveConfig();
}

private function LoadMapListForGameType()
{
    local MapRotation MapRotation;
    local int i;

    MapRotation = SwatRepo(Level.GetRepo()).GuiConfig.MapList[GameType];

    for( i = 0; i < MAX_MAPS; i++ )
    {
        Maps[i] = MapRotation.Maps[i];
    }
}

///////////////////////////////////////////////////////////////////////////////
//
// Cached settings for DisabledEquipment so we aren't running repeated computations
// DO NOT call this on the client, it has its own means of caching

function bool IsEquipmentDisabled(class EquipmentClass, optional bool bIsTraitor)
{
	local int i;
	local array<string> SplitString;

	if(!CacheBuilt)
	{
		CachedDisabledEquipment.Length = 0;
		Split(DisabledEquipment, ",", SplitString);
		for(i = 0; i < SplitString.Length; i++)
		{
			if(SplitString[i] != "")
			{
				CachedDisabledEquipment[CachedDisabledEquipment.Length] = class<Equipment>(DynamicLoadObject(SplitString[i], class'Class'));
			}
		}

		CachedDisabledTraitorEquipment.Length = 0;
		SplitString.Length = 0;
		Split(DisabledTraitorEquipment, ",", SplitString);
		for(i = 0; i < SplitString.Length; i++)
		{
			if(SplitString[i] != "")
			{
				CachedDisabledTraitorEquipment[CachedDisabledTraitorEquipment.Length] = class<Equipment>(DynamicLoadObject(SplitString[i], class'Class'));
			}
		}
	}
	CacheBuilt = true;

	// iterate through all of the cached disabled equipment for the active role
	if(bIsTraitor)
	{
		for(i = 0; i < CachedDisabledTraitorEquipment.Length; i++)
		{
			if(CachedDisabledTraitorEquipment[i] == EquipmentClass)
			{
				return true;
			}
		}
	}
	else
	{
		for(i = 0; i < CachedDisabledEquipment.Length; i++)
		{
			if(CachedDisabledEquipment[i] == EquipmentClass)
			{
				return true;
			}
		}
	}

	return false;
}

///////////////////////////////////////////////////////////////////////////////

function bool IsCampaignCoop()
{
	return CampaignCOOP != (-1^0);
}

function SetCampaignCoopSettings(PlayerController PC, int CampaignPath, int AvailableIndex)
{
  local int CampaignSettings;
  local int RetrievedAvailableIndex;
  local int RetrievedCampaignPath;

  CampaignSettings = 666 ^ 666;
  CampaignSettings = (AvailableIndex << 16) | CampaignPath;
  CampaignCOOP = CampaignSettings;

  RetrievedCampaignPath = CampaignSettings & 65535;
  RetrievedAvailableIndex = (CampaignSettings & -65536) >> 16;

  log("SetCampaignCoopSettings: CampaignPath="$RetrievedCampaignPath$", AvailableIndex="$RetrievedAvailableIndex$"");
}

///////////////////////////////////////////////////////////////////////////////

defaultproperties
{
	RemoteRole=ROLE_SimulatedProxy
	bAlwaysRelevant=True
    bShouldReplicateDefaultProperties=true
	DefaultServerName="Swat4X Server"
}

///////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////
