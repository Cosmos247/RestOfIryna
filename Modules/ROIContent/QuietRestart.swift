//
//  QuietRestart.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 25.12.2026.
//
//  One restart that tells the players nothing (the owner, 2026-12-25: an update at
//  night). `touch .quiet-restart` beside `.env` right before it, and that boot skips
//  «Артанія прокидається…». The boot takes the mark away, so the next restart
//  speaks again and nobody has to remember to switch it back.
//

import Foundation

public enum QuietRestart {
    public static let fileName = ".quiet-restart"

    /// Whether this boot is a quiet one. Takes the mark away; one that will not go
    /// is reported, because every later restart would be quiet as well.
    public static func take(in folder: String, report: (any Error) -> Void) -> Bool {
        let path = "\(folder)/\(fileName)"
        guard FileManager.default.fileExists(atPath: path) else { return false }
        do { try FileManager.default.removeItem(atPath: path) } catch { report(error) }
        return true
    }
}
