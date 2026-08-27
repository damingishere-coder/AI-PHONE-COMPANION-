#if !COMMAND_LINE_VALIDATION
import SwiftData
public typealias AppModelContainer = ModelContainer
#else
public typealias AppModelContainer = ValidationModelContainer
#endif

@MainActor
public struct AppServices {
    public let taRepository: any TARepository
    public let callRecordRepository: any CallRecordRepository
    public let memoryRepository: any MemoryRepository
    public let futureEventRepository: any FutureEventRepository
    public let relationshipEventRepository: any RelationshipEventRepository
    public let voiceProvider: any RealtimeVoiceProvider

    public init(modelContainer: AppModelContainer, configuration: AppConfiguration) {
        let context = modelContainer.mainContext
        taRepository = SwiftDataTARepository(context: context)
        callRecordRepository = SwiftDataCallRecordRepository(context: context)
        memoryRepository = SwiftDataMemoryRepository(context: context)
        futureEventRepository = SwiftDataFutureEventRepository(context: context)
        relationshipEventRepository = SwiftDataRelationshipEventRepository(context: context)
        voiceProvider = RealtimeVoiceProviderFactory.make(configuration: configuration)
    }
}
