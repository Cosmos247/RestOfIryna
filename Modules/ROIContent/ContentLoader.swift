//
//  ContentLoader.swift
//  RestOfIryna
//
//  Created by Dmytro Ihnatyuhin on 29.08.2026.
//
//  Reads `content/data/*.json` into a `ContentBundle`.
//
//  The only interesting part is error rendering. A raw `DecodingError` reads
//  like "The data couldn't be read because it isn't in the correct format",
//  which tells a balance designer nothing. Every throw here names the file, the
//  index inside the array, the record's `id` when it can be recovered, and what
//  was expected.
//
//  The loader never sorts. `EnemyCatalog.pickFor` selects with
//  `filter().randomElement()`, so array order decides which enemy a given RNG
//  draw returns; reordering would silently change every seeded simulation.
//

import Foundation

public enum ContentLoader {

    /// Files loaded in this order; the order also feeds the content hash.
    private static let manifestFile = "manifest.json"
    private static let itemsFile    = "items.json"
    private static let enemiesFile  = "enemies.json"
    private static let recipesFile  = "recipes.json"
    private static let weaponsFile  = "weapon_upgrades.json"
    private static let bagsFile     = "bags.json"
    private static let estateFile   = "estate_upgrades.json"
    private static let traderFile   = "trader.json"
    private static let tavernFile   = "tavern.json"
    private static let marketFile   = "market.json"
    private static let guildFile    = "guild.json"
    private static let arenaFile    = "arena.json"
    private static let masterFile   = "master.json"
    private static let plotsFile    = "plots.json"
    private static let fortuneFile  = "fortune.json"
    private static let questsFile   = "quests.json"
    private static let kingFile     = "king.json"
    private static let trainingFile = "training_ground.json"
    private static let treasuryFile = "treasury.json"
    private static let stableFile   = "stable.json"
    private static let referralsFile = "referrals.json"
    private static let eventsFile   = "events.json"
    private static let zonesFile    = "zones.json"
    private static let raritiesFile = "rarities.json"
    private static let setsFile     = "sets.json"
    private static let budgetFile   = "tuning/budget.json"
    // The six balance tables live in a `tuning/` subdirectory: they are read by
    // whoever is tuning the game, not by whoever is adding content, and mixing
    // them into the same listing as `items.json` buries that distinction.
    private static let combatTuningFile      = "tuning/combat.json"
    private static let vigorTuningFile       = "tuning/vigor.json"
    private static let explorationTuningFile = "tuning/exploration.json"
    private static let progressionTuningFile = "tuning/progression.json"
    private static let economyTuningFile     = "tuning/economy.json"
    private static let timeTuningFile        = "tuning/time.json"

    public static func load(from root: URL) throws -> ContentBundle {
        var hashState = FNV1a()

        let manifestData = try read(manifestFile, in: root, into: &hashState)
        let manifest: ManifestDTO = try decode(manifestData, as: ManifestDTO.self, file: manifestFile)
        guard manifest.schemaVersion == ContentSchema.current else {
            throw ContentError.schemaMismatch(found: manifest.schemaVersion, expected: ContentSchema.current)
        }

        let itemsData = try read(itemsFile, in: root, into: &hashState)
        let itemFile: ItemFileDTO = try decode(itemsData, as: ItemFileDTO.self, file: itemsFile)

        let enemiesData = try read(enemiesFile, in: root, into: &hashState)
        let enemyFile: EnemyFileDTO = try decode(enemiesData, as: EnemyFileDTO.self, file: enemiesFile)

        let recipesData = try read(recipesFile, in: root, into: &hashState)
        let recipeFile: RecipeFileDTO = try decode(recipesData, as: RecipeFileDTO.self, file: recipesFile)

        let weaponsData = try read(weaponsFile, in: root, into: &hashState)
        let weaponFile: WeaponUpgradeFileDTO = try decode(weaponsData, as: WeaponUpgradeFileDTO.self, file: weaponsFile)

        let bagsData = try read(bagsFile, in: root, into: &hashState)
        let bagFile: BagFileDTO = try decode(bagsData, as: BagFileDTO.self, file: bagsFile)

        let estateData = try read(estateFile, in: root, into: &hashState)
        let estateFileDTO: EstateUpgradeFileDTO = try decode(estateData, as: EstateUpgradeFileDTO.self, file: estateFile)

        let traderData = try read(traderFile, in: root, into: &hashState)
        let traderFileDTO: TraderFileDTO = try decode(traderData, as: TraderFileDTO.self, file: traderFile)

        let tavernData = try read(tavernFile, in: root, into: &hashState)
        let tavernFileDTO: TavernFileDTO = try decode(tavernData, as: TavernFileDTO.self, file: tavernFile)

        let marketData = try read(marketFile, in: root, into: &hashState)
        let marketFileDTO: MarketFileDTO = try decode(marketData, as: MarketFileDTO.self, file: marketFile)

        let guildData = try read(guildFile, in: root, into: &hashState)
        let guildFileDTO: GuildFileDTO = try decode(guildData, as: GuildFileDTO.self, file: guildFile)

        let arenaData = try read(arenaFile, in: root, into: &hashState)
        let arenaFileDTO: ArenaFileDTO = try decode(arenaData, as: ArenaFileDTO.self, file: arenaFile)

        let masterData = try read(masterFile, in: root, into: &hashState)
        let masterFileDTO: MasterFileDTO = try decode(masterData, as: MasterFileDTO.self, file: masterFile)

        let plotsData = try read(plotsFile, in: root, into: &hashState)
        let plotsFileDTO: PlotFileDTO = try decode(plotsData, as: PlotFileDTO.self, file: plotsFile)

        let fortuneData = try read(fortuneFile, in: root, into: &hashState)
        let fortuneFileDTO: FortuneFileDTO = try decode(fortuneData, as: FortuneFileDTO.self, file: fortuneFile)

        let questsData = try read(questsFile, in: root, into: &hashState)
        let questsFileDTO: QuestFileDTO = try decode(questsData, as: QuestFileDTO.self, file: questsFile)

        let kingData = try read(kingFile, in: root, into: &hashState)
        let kingFileDTO: KingFileDTO = try decode(kingData, as: KingFileDTO.self, file: kingFile)

        let trainingData = try read(trainingFile, in: root, into: &hashState)
        let trainingFileDTO: TrainingGroundFileDTO = try decode(trainingData, as: TrainingGroundFileDTO.self, file: trainingFile)

        let treasuryData = try read(treasuryFile, in: root, into: &hashState)
        let treasuryFileDTO: TreasuryFileDTO = try decode(treasuryData, as: TreasuryFileDTO.self, file: treasuryFile)

        let stableData = try read(stableFile, in: root, into: &hashState)
        let stableFileDTO: StableFileDTO = try decode(stableData, as: StableFileDTO.self, file: stableFile)

        let referralsData = try read(referralsFile, in: root, into: &hashState)
        let referralsFileDTO: ReferralFileDTO = try decode(referralsData, as: ReferralFileDTO.self, file: referralsFile)

        let eventsData = try read(eventsFile, in: root, into: &hashState)
        let eventsFileDTO: EventFileDTO = try decode(eventsData, as: EventFileDTO.self, file: eventsFile)

        let zonesData = try read(zonesFile, in: root, into: &hashState)
        let zoneFile: ZoneFileDTO = try decode(zonesData, as: ZoneFileDTO.self, file: zonesFile)

        let raritiesData = try read(raritiesFile, in: root, into: &hashState)
        let rarityFile: RarityFileDTO = try decode(raritiesData, as: RarityFileDTO.self, file: raritiesFile)

        let setsData = try read(setsFile, in: root, into: &hashState)
        let setFile: SetFileDTO = try decode(setsData, as: SetFileDTO.self, file: setsFile)

        let budgetData = try read(budgetFile, in: root, into: &hashState)
        let budgetTuning: BudgetTuningDTO = try decode(budgetData, as: BudgetTuningDTO.self, file: budgetFile)

        let combatTuningData = try read(combatTuningFile, in: root, into: &hashState)
        let combatTuning: CombatTuningDTO = try decode(combatTuningData, as: CombatTuningDTO.self, file: combatTuningFile)

        let vigorTuningData = try read(vigorTuningFile, in: root, into: &hashState)
        let vigorTuning: VigorTuningDTO = try decode(vigorTuningData, as: VigorTuningDTO.self, file: vigorTuningFile)

        let explorationTuningData = try read(explorationTuningFile, in: root, into: &hashState)
        let explorationTuning: ExplorationTuningDTO = try decode(explorationTuningData, as: ExplorationTuningDTO.self, file: explorationTuningFile)

        let progressionTuningData = try read(progressionTuningFile, in: root, into: &hashState)
        let progressionTuning: ProgressionTuningDTO = try decode(progressionTuningData, as: ProgressionTuningDTO.self, file: progressionTuningFile)

        let economyTuningData = try read(economyTuningFile, in: root, into: &hashState)
        let economyTuning: EconomyTuningDTO = try decode(economyTuningData, as: EconomyTuningDTO.self, file: economyTuningFile)

        let timeTuningData = try read(timeTuningFile, in: root, into: &hashState)
        let timeTuning: TimeTuningDTO = try decode(timeTuningData, as: TimeTuningDTO.self, file: timeTuningFile)

        return ContentBundle(
            manifest: manifest,
            items: itemFile.items,
            enemies: enemyFile.enemies,
            enemyArchetypes: enemyFile.archetypes,
            recipes: recipeFile.recipes,
            rarities: rarityFile.rarities,
            gearSets: setFile.sets,
            budget: budgetTuning,
            starterRecipeIds: recipeFile.starterRecipeIds,
            recipeUnlocks: recipeFile.unlocks,
            weaponLadders: weaponFile.ladders,
            weaponDurabilityByTier: weaponFile.durabilityByTier,
            bags: bagFile,
            estateUpgrades: estateFileDTO,
            trader: traderFileDTO,
            tavern: tavernFileDTO,
            market: marketFileDTO,
            guild: guildFileDTO,
            arena: arenaFileDTO,
            master: masterFileDTO,
            plots: plotsFileDTO,
            fortune: fortuneFileDTO,
            quests: questsFileDTO,
            king: kingFileDTO,
            trainingGround: trainingFileDTO,
            treasury: treasuryFileDTO,
            stable: stableFileDTO,
            referrals: referralsFileDTO,
            events: eventsFileDTO,
            zones: zoneFile,
            tuning: TuningBundleDTO(
                combat: combatTuning,
                vigor: vigorTuning,
                exploration: explorationTuning,
                progression: progressionTuning,
                economy: economyTuning,
                time: timeTuning),
            contentHash: hashState.hexDigest
        )
    }

    /// Canonical encoder for everything the pipeline writes. `sortedKeys` makes
    /// the byte-for-byte round-trip check in the exporter deterministic.
    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    // MARK: - Internals

    private static func read(_ name: String, in root: URL, into hash: inout FNV1a) throws -> Data {
        let url = root.appendingPathComponent(name)
        guard let data = FileManager.default.contents(atPath: url.path) else {
            throw ContentError.missingFile(name)
        }
        hash.combine(data)
        return data
    }

    private static func decode<T: Decodable>(_ data: Data, as type: T.Type, file: String) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch let error as DecodingError {
            throw ContentError.decodeFailed(file: file, detail: render(error, data: data))
        } catch {
            throw ContentError.decodeFailed(file: file, detail: "\(error)")
        }
    }

    /// Turn a `DecodingError` into something a designer can act on.
    private static func render(_ error: DecodingError, data: Data) -> String {
        switch error {
        case .keyNotFound(let key, let ctx):
            return "\(path(ctx.codingPath)) — required field \"\(key.stringValue)\" is missing"
        case .typeMismatch(let expected, let ctx):
            return "\(path(ctx.codingPath)) — expected \(expected), found something else"
        case .valueNotFound(let expected, let ctx):
            return "\(path(ctx.codingPath)) — \(expected) is null but required"
        case .dataCorrupted(let ctx):
            return "\(path(ctx.codingPath)) — \(ctx.debugDescription)"
        @unknown default:
            return "\(error)"
        }
    }

    /// `items[17].gearStats.attack` rather than an array of opaque key objects.
    private static func path(_ codingPath: [any CodingKey]) -> String {
        guard !codingPath.isEmpty else { return "<root>" }
        var out = ""
        for key in codingPath {
            if let index = key.intValue {
                out += "[\(index)]"
            } else {
                out += out.isEmpty ? key.stringValue : ".\(key.stringValue)"
            }
        }
        return out
    }
}

// MARK: - FNV-1a

/// Same hash the quest system uses for derived daily assignment
/// (`QuestCatalog`), kept here so the content pipeline adds no dependency.
struct FNV1a {
    private var hash: UInt64 = 0xcbf29ce484222325
    private static let prime: UInt64 = 0x100000001b3

    mutating func combine(_ data: Data) {
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* Self.prime
        }
    }

    var hexDigest: String {
        String(format: "%08x", UInt32(truncatingIfNeeded: hash))
    }
}
