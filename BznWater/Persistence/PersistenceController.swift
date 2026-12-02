import CoreData

final class WaterEntry: NSManagedObject, Identifiable {
    @NSManaged var id: UUID
    @NSManaged var amountMl: Int32
    @NSManaged var date: Date
    @NSManaged var source: String
    @NSManaged var note: String?
}

final class DayRecord: NSManagedObject, Identifiable {
    @NSManaged var id: UUID
    @NSManaged var day: Date
    @NSManaged var targetMl: Int32
    @NSManaged var consumedMl: Int32
    @NSManaged var wasTrainingDay: Bool
    @NSManaged var wakeDate: Date?
    @NSManaged var completed: Bool
}

final class PersistenceController {
    static let shared = PersistenceController()

    let container: NSPersistentContainer

    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "BznWater", managedObjectModel: Self.model)

        if inMemory {
            container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        } else {
            container.persistentStoreDescriptions.forEach {
                $0.shouldMigrateStoreAutomatically = true
                $0.shouldInferMappingModelAutomatically = true
            }
        }

        container.loadPersistentStores { _, error in
            if let error = error as NSError? {
                assertionFailure("Core Data store failed: \(error), \(error.userInfo)")
            }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
    }

    // MARK: Programmatic model — avoids .xcdatamodeld drift and keeps iOS 16 support clean.

    private static var model: NSManagedObjectModel {
        let model = NSManagedObjectModel()

        let entry = NSEntityDescription()
        entry.name = "WaterEntry"
        entry.managedObjectClassName = NSStringFromClass(WaterEntry.self)
        entry.properties = [
            attribute("id", .UUIDAttributeType),
            attribute("amountMl", .integer32AttributeType),
            attribute("date", .dateAttributeType),
            attribute("source", .stringAttributeType),
            attribute("note", .stringAttributeType, optional: true)
        ]

        let day = NSEntityDescription()
        day.name = "DayRecord"
        day.managedObjectClassName = NSStringFromClass(DayRecord.self)
        day.properties = [
            attribute("id", .UUIDAttributeType),
            attribute("day", .dateAttributeType),
            attribute("targetMl", .integer32AttributeType),
            attribute("consumedMl", .integer32AttributeType),
            attribute("wasTrainingDay", .booleanAttributeType),
            attribute("wakeDate", .dateAttributeType, optional: true),
            attribute("completed", .booleanAttributeType)
        ]

        model.entities = [entry, day]
        return model
    }

    private static func attribute(_ name: String, _ type: NSAttributeType, optional: Bool = false) -> NSAttributeDescription {
        let a = NSAttributeDescription()
        a.name = name
        a.attributeType = type
        a.isOptional = optional
        return a
    }

    func save() {
        let ctx = container.viewContext
        guard ctx.hasChanges else { return }
        do { try ctx.save() } catch {
            ctx.rollback()
        }
    }

    func newEntry(amountMl: Int, date: Date = Date(), source: String = "quick", note: String? = nil) -> WaterEntry {
        let entry = WaterEntry(context: container.viewContext)
        entry.id = UUID()
        entry.amountMl = Int32(amountMl)
        entry.date = date
        entry.source = source
        entry.note = note
        return entry
    }
}
