#if !COMMAND_LINE_VALIDATION
import SwiftData
public typealias AppModelContainer = ModelContainer
#else
public typealias AppModelContainer = ValidationModelContainer
#endif

@MainActor
public struct TayaAppEnvironment {
    public let configuration: AppConfiguration
    public let taRepository: any TARepository
    public let callRecordRepository: any CallRecordRepository
    public let memoryRepository: any MemoryRepository
    public let futureEventRepository: any FutureEventRepository
    public let relationshipEventRepository: any RelationshipEventRepository
    public let localDataManager: LocalDataManager
    public let voiceProviderFactory: any RealtimeVoiceProviderMaking
    public let audioServiceFactory: any RealtimeAudioServiceFactory
    public let ringtoneServiceFactory: any CallRingtoneServiceFactory

    public var audioCapabilities: RealtimeAudioCapabilities {
        audioServiceFactory.capabilities
    }

    public init(
        modelContainer: AppModelContainer,
        configuration: AppConfiguration,
        voiceProviderFactory: any RealtimeVoiceProviderMaking = DefaultRealtimeVoiceProviderFactory(),
        audioServiceFactory: any RealtimeAudioServiceFactory = DefaultRealtimeAudioServiceFactory(),
        ringtoneServiceFactory: any CallRingtoneServiceFactory = DefaultCallRingtoneServiceFactory()
    ) {
        self.configuration = configuration
        let context = modelContainer.mainContext
        taRepository = SwiftDataTARepository(context: context)
        callRecordRepository = SwiftDataCallRecordRepository(context: context)
        memoryRepository = SwiftDataMemoryRepository(context: context)
        futureEventRepository = SwiftDataFutureEventRepository(context: context)
        relationshipEventRepository = SwiftDataRelationshipEventRepository(context: context)
        localDataManager = LocalDataManager(context: context)
        self.voiceProviderFactory = voiceProviderFactory
        self.audioServiceFactory = audioServiceFactory
        self.ringtoneServiceFactory = ringtoneServiceFactory
    }

    public func makeVoiceProvider() -> any RealtimeVoiceProvider {
        voiceProviderFactory.make(configuration: configuration)
    }

    public func makeAudioService() throws -> any RealtimeAudioService {
        try audioServiceFactory.make()
    }

    public func makeRingtoneService() -> any CallRingtoneService {
        ringtoneServiceFactory.make()
    }
}

@available(*, deprecated, renamed: "TayaAppEnvironment")
public typealias AppServices = TayaAppEnvironment
