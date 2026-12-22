//
//  ConsistencyLockBackup.swift
//  FitLog
//
//  Optional backup restore helper. Legacy snapshots omit the key and leave
//  the on-device Consistency Lock store unchanged.
//

import Foundation

enum ConsistencyLockBackup {
    static func restoreFromBackupSnapshot(_ snapshot: BackupSnapshot) {
        guard let envelope = snapshot.consistencyLock else { return }
        try? UserDefaultsConsistencyLockStore().saveEnvelope(envelope)
    }
}
