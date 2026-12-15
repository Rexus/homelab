package ProtectedLoggingJobHealth {
    private import Parts::Part;
    private import ScalarValues::Boolean;
    private import HomelabCapabilityArchitecture::InfrastructureHealthNotice;
    private import IndependentOperationsProductArchitecture::CheckpointVerifierAndRestic;
    private import IndependentOperationsProductArchitecture::CompletedCheckpointInput;
    private import IndependentOperationsProductArchitecture::CompletedCheckpointOutput;
    private import IndependentOperationsProductArchitecture::EncryptedLoggingBackupInput;
    private import IndependentOperationsProductArchitecture::EncryptedLoggingBackupOutput;
    private import IndependentOperationsProductArchitecture::OriginalEvidenceRecordInput;
    private import IndependentOperationsProductArchitecture::OriginalEvidenceRecordOutput;
    private import IndependentOperationsProductArchitecture::ProtectedLogDataDisk;
    private import IndependentOperationsProductArchitecture::ProtectedLogGuestOs;

    item def TimerRunRequest;
    port def TimerRunOutput { out item run : TimerRunRequest; }
    port def TimerRunInput { in item run : TimerRunRequest; }

    item def CheckpointRunFindings {
        attribute completedCheckpointPublished : Boolean;
        attribute requiredSourcesRecent : Boolean;
        attribute declaredBacklogWithinWindow : Boolean;
        attribute storageHeadroomAccepted : Boolean;
        attribute positiveCheckInPermitted : Boolean = completedCheckpointPublished and
            requiredSourcesRecent and declaredBacklogWithinWindow and storageHeadroomAccepted;
        doc /* The writer creates hash-addressed manifests and chunks and commits its cursor before
            the health gate. Required-source checks include receiver-time sanity. A committed
            checkpoint can survive a failed health check and must not trigger the success ping. */
    }

    item def BackupRunFindings {
        attribute sourceMountAccepted : Boolean;
        attribute repositoryMountAccepted : Boolean;
        attribute selectedCheckpointsVerified : Boolean;
        attribute encryptedBackupCompleted : Boolean;
        attribute repositoryCheckPassed : Boolean;
        attribute positiveCheckInPermitted : Boolean = sourceMountAccepted and repositoryMountAccepted and
            selectedCheckpointsVerified and encryptedBackupCompleted and repositoryCheckPassed;
        doc /* The recovery host reads the commissioned source mount with read-only credentials.
            It exports only verified manifests and referenced chunks to the intended repository.
            Partial backup, wrong mount or failed repository check suppresses the backup ping. */
    }

    item def CheckpointSuccessCheckIn {
        doc /* A positive result reported to the checkpoint-specific private HTTPS endpoint.
            It reports one job's publication and health. It conveys no protected originals
            and certifies neither a storage-owned snapshot nor an independent backup. */
    }
    item def BackupSuccessCheckIn {
        doc /* A positive result reported after source verification, backup and repository check.
            A received ping does not certify a later isolated restore or an offsite copy. */
    }
    port def CheckpointCheckInInput { in item pulse[0..1] : CheckpointSuccessCheckIn; }
    port def CheckpointCheckInOutput { out item pulse[0..1] : CheckpointSuccessCheckIn; }
    port def BackupCheckInInput { in item pulse[0..1] : BackupSuccessCheckIn; }
    port def BackupCheckInOutput { out item pulse[0..1] : BackupSuccessCheckIn; }
    port def LoggingHealthNoticeInput { in item notice : InfrastructureHealthNotice; }
    port def LoggingHealthNoticeOutput { out item notice : InfrastructureHealthNotice; }

    part <'HL-LOG-JOB-HEALTH'> 'Protected logging job health' {
        ref part <'HL-LOG-JOB-ARCHIVE-RUNTIME'> 'Existing receiver guest OS' : ProtectedLogGuestOs =
            IndependentOperationsProductArchitecture::'Protected logging reference path'.'log-1'.'EL10 guest OS';
        ref part <'HL-LOG-JOB-ORIGINALS'> 'Local protected originals' : ProtectedLogDataDisk =
            IndependentOperationsProductArchitecture::'Protected logging reference path'.'Local log storage' {
            port checkpointSource : OriginalEvidenceRecordOutput;
        }
        part <'HL-LOG-JOB-ARCHIVE-TIMER'> 'Checkpoint timer' {
            port starts : TimerRunOutput;
            doc /* security-log-archive.timer runs independent of the backup calendar. The
                approved collector interval and aligned external deadline remain site inputs. */
        }
        part <'HL-LOG-JOB-ARCHIVE'> 'Checkpoint job on log-1' {
            port starts : TimerRunInput;
            port originals : OriginalEvidenceRecordInput;
            port published : CompletedCheckpointOutput;
            port success : CheckpointCheckInOutput;
            item findings : CheckpointRunFindings;
            assert constraint {
                SequenceFunctions::size(success.pulse) == 0 or findings.positiveCheckInPermitted
            }
            doc /* Systemd starts logging_checkpoint.py on guarded local and NAS mounts.
                Track the committed manifest separately from the required-source, lag and
                capacity checks. ExecStartPost invokes the private curl configuration only
                when the writer and its health checks return success. Curl/delivery can still fail. */
        }
        ref part <'HL-LOG-JOB-NAS'> 'Qualified NAS archive' : Part =
            IndependentOperationsProductArchitecture::'Protected logging reference path'.'Qualified NAS archive' {
            port publishedIn : CompletedCheckpointInput;
            port recoveryReadOut : CompletedCheckpointOutput;
            doc /* Site storage administrators qualify and operate NAS snapshots separately.
                The collector's transfer credential cannot certify their execution. */
        }
        part <'HL-LOG-JOB-BACKUP-TIMER'> 'Independent backup timer' {
            port starts : TimerRunOutput;
            doc /* security-log-backup.timer runs on an independently approved recovery host.
                The calendar and backup-specific missed-success deadline remain site inputs. */
        }
        ref part <'HL-LOG-JOB-BACKUP'> 'Verifier and restic on recovery host' : CheckpointVerifierAndRestic =
            IndependentOperationsProductArchitecture::'Protected logging reference path'.'Independent recovery host / rec-1'.'Recovery guest OS'.'Checkpoint verifier and restic' {
            port starts : TimerRunInput;
            port verifiedCheckpointIn : CompletedCheckpointInput :>> CheckpointVerifierAndRestic::verifiedCheckpointIn;
            port encryptedBackupOut : EncryptedLoggingBackupOutput :>> CheckpointVerifierAndRestic::encryptedBackupOut;
            port success : BackupCheckInOutput;
            item findings : BackupRunFindings;
            assert constraint {
                SequenceFunctions::size(success.pulse) == 0 or findings.positiveCheckInPermitted
            }
            doc /* backup.sh requires the accepted repository source/type and read-only archive
                mount marker. Verify manifest/chunk integrity and build the exact list, then
                run native restic backup and restic check before a separate success ping. */
        }
        ref part <'HL-LOG-JOB-RESTIC-REPO'> 'Independent encrypted repository' : Part =
            IndependentOperationsProductArchitecture::'Protected logging reference path'.'Independent encrypted restic repository' {
            port encryptedBackupIn : EncryptedLoggingBackupInput;
        }
        ref part <'HL-LOG-JOB-WATCHDOG'> 'Independent external watchdog' : Part {
            port checkpoint : CheckpointCheckInInput;
            port backup : BackupCheckInInput;
            port missed : LoggingHealthNoticeOutput;
            doc /* Checkpoint and backup have distinct approved HTTPS check identities and
                deadlines even when the same observer service hosts them. The service and
                notification route must survive loss of the producer jobs. A missed check
                indicates loss of positive reporting, not the cause. Commission endpoint
                scope, independence, credential custody and delivery at the site. */
        }
        ref part <'HL-LOG-JOB-OPERATOR'> 'Authorized alert recipient' : Part {
            port missed : LoggingHealthNoticeInput;
        }

        allocation <'HL-LOG-JOB-ARCHIVE-PLACEMENT'> 'Runs on the existing receiver'
            allocate 'Checkpoint job on log-1' to 'Existing receiver guest OS';
        allocation <'HL-LOG-JOB-ARCHIVE-TIMER-PLACEMENT'> 'Schedules on the existing receiver'
            allocate 'Checkpoint timer' to 'Existing receiver guest OS';
        flow <'HL-LOG-JOB-START-ARCHIVE'> 'Separate checkpoint interval'
            from 'Checkpoint timer'.starts.run to 'Checkpoint job on log-1'.starts.run;
        flow <'HL-LOG-JOB-ORIGINALS-READ'> 'Read originals from local storage'
            from 'Local protected originals'.checkpointSource.payload to 'Checkpoint job on log-1'.originals.payload;
        flow <'HL-LOG-JOB-PUBLISH'> 'Publish completed manifest and chunks'
            from 'Checkpoint job on log-1'.published.payload to 'Qualified NAS archive'.publishedIn.payload;
        flow <'HL-LOG-JOB-ARCHIVE-CHECK-IN'> 'Checkpoint success check-in'
            from 'Checkpoint job on log-1'.success.pulse to 'Independent external watchdog'.checkpoint.pulse;
        flow <'HL-LOG-JOB-START-BACKUP'> 'Separate backup calendar'
            from 'Independent backup timer'.starts.run to 'Verifier and restic on recovery host'.starts.run;
        flow <'HL-LOG-JOB-VERIFY-SOURCES'> 'Read-only checkpoint verification'
            from 'Qualified NAS archive'.recoveryReadOut.payload to 'Verifier and restic on recovery host'.verifiedCheckpointIn.payload;
        flow <'HL-LOG-JOB-RETAIN-BACKUP'> 'Write encrypted restic backup'
            from 'Verifier and restic on recovery host'.encryptedBackupOut.payload to 'Independent encrypted repository'.encryptedBackupIn.payload;
        flow <'HL-LOG-JOB-BACKUP-CHECK-IN'> 'Backup success check-in'
            from 'Verifier and restic on recovery host'.success.pulse to 'Independent external watchdog'.backup.pulse;
        flow <'HL-LOG-JOB-MISSED-CHECK'> 'Missed check notification'
            from 'Independent external watchdog'.missed.notice to 'Authorized alert recipient'.missed.notice;

        doc /* Stage 3 NAS-reference operations only. The original, checkpoint, NAS snapshot,
            verified backup and independently exercised restore remain distinct observations.
            Neither watchdog check-in carries the durable operation receipt required for
            qualified Control acknowledgment. The mon-1 detector has its own health path. */
    }

    verification def <'HL-VC-LOGGING-JOB-CHECKINS'> assessLoggingJobCheckIns {
        subject jobs = 'Protected logging job health';
        objective { doc /* Verify separate positive check-ins and independent missed-success
            alarms for the checkpoint and backup jobs in the accepted NAS profile. */ }
        doc Method /* Planned. Record exact timers, accepted mounts, source catalogue,
            independent watch deadlines, private endpoint ownership and alert recipient.
            Exercise one successful run of each. Fail checkpoint health after publication
            and observe preserved checkpoint plus no success check-in. Reject wrong/missing
            mounts, unverified content, a failed/partial backup and failed repository check.
            Independently withhold each success or interrupt delivery and observe the correct
            missed deadline without relabeling it a NAS snapshot, restore or receipt result. */
    }
    dependency <'HL-LOG-JOB-VERIFY-CHECKPOINT'> 'Keeps storage and restore qualification separate'
        from assessLoggingJobCheckIns to HomelabTrustAndEvidenceVerification::assessOfflineEvidenceCheckpoint;
    dependency <'HL-LOG-JOB-VERIFY-NOTIFICATION'> 'Uses independent observer criteria'
        from assessLoggingJobCheckIns to HomelabTrustAndEvidenceVerification::assessIndependentHealthNotification;
}
