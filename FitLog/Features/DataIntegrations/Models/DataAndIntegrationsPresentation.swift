//
//  DataAndIntegrationsPresentation.swift
//  FitLog
//
//  Hairline section titles and Switch to Carbide copy for Data & Integrations.
//

import Foundation

enum DataAndIntegrationsPresentation {
    static let switchSectionTitle = "Switch to Carbide / Import"
    static let switchTitle = "Switch to Carbide"
    static let switchDetail = "Import workout history from Hevy, Strong, Fitbod, JEFIT, or Boostcamp."
    static let switchHint = "Opens a file picker. Competitor CSV files merge history after you confirm the preview."
    static let importBackupTitle = "Import \(AppBrand.name) backup"
    static let importBackupDetail = "Restore a \(AppBrand.name) CSV, JSON, or .fitlog file. This replaces data on this device."
    static let importBackupHint = "Opens a file picker for a \(AppBrand.name) backup. A local snapshot is saved first."

    static let exportSectionTitle = "Export"
    static let backupsSectionTitle = "Local backups & snapshots"
    static let integrationsSectionTitle = "Integrations / HealthKit"
    static let accountSectionTitle = "Account / Reset"
    static let unitsSectionTitle = "Units"

    static let healthReadCaption =
        "Readiness reads sleep, HRV, and resting heart rate from Apple Health. Those samples stay on this iPhone."
    static let healthWriteCaption =
        "Workout sync is optional. When enabled, completed sessions can be written to Apple Health."

    static let accountRowTitle = "Account"
    static let accountRowHint = "Opens sign-in, sign out, delete account, and erase-all-data options"
    static let resetCaption =
        "Delete Account and Erase all app data live on the Account screen. A local recovery snapshot is saved before erase."

    static let unitsCaption = "Workout weights are stored consistently; this only changes labels and step size."
}
