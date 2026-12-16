// Avid's Pro Tools Scripting SDK commands by name and number. IDs 1 to 117 were read from the
// CommandId enum in py-ptsl's generated stubs (BSD-3-Clause); the later ones from Pro Tools 2025.6 and
// 2025.10 notes. Names and numbers only: no part of Avid's schema is copied here. A command missing from
// this list still runs by number.

extension PTSL {
    /// Every command SonicFlow can name, from 0 (CreateSession) to 159.
    public static let commandIDs: [String: Int] = [
        "CreateSession": 0,
        "OpenSession": 1, "Import": 2, "GetTrackList": 3, "SelectAllClipsOnTrack": 4,
        "ExtendSelectionToTargetTracks": 5, "TrimToSelection": 6, "CreateFadesBasedOnPreset": 7, "RenameTargetTrack": 8,
        "ConsolidateClip": 9, "ExportClipsAsFiles": 10, "ExportSelectedTracksAsAAFOMF": 11, "GetTaskStatus": 12,
        "HostReadyCheck": 13, "RefreshTargetAudioFiles": 14, "RefreshAllModifiedAudioFiles": 15, "GetFileLocation": 16,
        "CloseSession": 17, "SaveSession": 18, "SaveSessionAs": 19, "Cut": 20,
        "Copy": 21, "Paste": 22, "Clear": 23, "CutSpecial": 24,
        "CopySpecial": 25, "ClearSpecial": 26, "PasteSpecial": 27, "ExportMix": 28,
        "Spot": 29, "ExportSessionInfoAsText": 30, "GetDynamicProperties": 31, "SetPlaybackMode": 32,
        "SetRecordMode": 33, "GetSessionAudioFormat": 34, "GetSessionSampleRate": 35, "GetSessionBitDepth": 36,
        "GetSessionInterleavedState": 37, "GetSessionTimeCodeRate": 38, "GetSessionFeetFramesRate": 39, "GetSessionAudioRatePullSettings": 40,
        "GetSessionVideoRatePullSettings": 41, "GetSessionName": 42, "GetSessionPath": 43, "GetSessionStartTime": 44,
        "GetSessionLength": 45, "SetSessionAudioFormat": 46, "SetSessionBitDepth": 47, "SetSessionInterleavedState": 48,
        "SetSessionTimeCodeRate": 49, "SetSessionFeetFramesRate": 50, "SetSessionAudioRatePullSettings": 51, "SetSessionVideoRatePullSettings": 52,
        "SetSessionStartTime": 53, "SetSessionLength": 54, "GetPTSLVersion": 55, "GetPlaybackMode": 56,
        "GetRecordMode": 57, "GetTransportArmed": 58, "GetTransportState": 59, "ClearMemoryLocation": 61,
        "RenameSelectedClip": 62, "RenameTargetClip": 63, "TogglePlayState": 64, "ToggleRecordEnable": 65,
        "PlayHalfSpeed": 66, "RecordHalfSpeed": 67, "EditMemoryLocation": 68, "GetMemoryLocations": 69,
        "RegisterConnection": 70, "CreateMemoryLocation": 71, "CreateNewTracks": 72, "SelectTracksByName": 73,
        "GetEditMode": 74, "SetEditMode": 75, "GetEditTool": 76, "SetEditTool": 77,
        "RecallZoomPreset": 78, "GetEditModeOptions": 79, "SetEditModeOptions": 80, "SetTimelineSelection": 81,
        "GetTimelineSelection": 82, "ImportVideo": 83, "SelectMemoryLocation": 84, "SetTrackMuteState": 85,
        "SetTrackSoloState": 86, "SetTrackSoloSafeState": 87, "SetTrackRecordEnableState": 88, "SetTrackRecordSafeEnableState": 89,
        "SetTrackInputMonitorState": 90, "SetTrackSmartDspState": 91, "SetTrackHiddenState": 92, "SetTrackInactiveState": 93,
        "SetTrackFrozenState": 94, "SetTrackOnlineState": 95, "SetTrackOpenState": 96, "GetSessionIDs": 97,
        "GetMemoryLocationsManageMode": 98, "SetMemoryLocationsManageMode": 99, "SetMainCounterFormat": 100, "SetSubCounterFormat": 101,
        "GetMainCounterFormat": 102, "GetSubCounterFormat": 103, "Undo": 104, "Redo": 105,
        "UndoAll": 106, "RedoAll": 107, "ClearUndoQueue": 108, "SetTrackDSPModeSafeState": 109,
        "GetSessionSystemDelayInfo": 110, "GroupClips": 111, "UngroupClips": 112, "UngroupAllClips": 113,
        "RegroupClips": 114, "RepeatSelection": 115, "DuplicateSelection": 116, "ClearAllMemoryLocations": 117,
        "GetExportMixSourceList": 128, "GetMonitorOutputPath": 130, "GetEditSelection": 131, "SubscribeToEvents": 132, "PollEvents": 135,
        "UnsubscribeFromEvents": 136, "CreateSignalPath": 146, "SetTrackMainOutputAssignments": 147, "GetTrackControlInfo": 148,
        "GetTrackControlBreakpoints": 149, "SetTrackControlBreakpoints": 150, "SetTrackColor": 153, "DeleteTracks": 157,
        "WriteSelectedTranscriptionToJSONFile": 159,
    ]
}
