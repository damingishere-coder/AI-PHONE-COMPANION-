import Foundation

public struct RealtimeToolExecutor: Sendable {
    public static let currentLocalTimeName = "get_current_local_time"

    public static let v1FunctionDefinitions = [RealtimeFunctionDefinition(
        name: currentLocalTimeName,
        description: "查询指定 IANA 时区当前的本地日期和时间。只在用户询问当前时间或另一个地区的当前时间时调用。",
        parameters: [
            "timeZone": RealtimeFunctionParameter(
                type: .string,
                description: "用户所问地点对应的 IANA 时区，例如 Asia/Shanghai。"
            )
        ],
        requiredParameters: ["timeZone"]
    )]

    public init() {}

    public func execute(
        _ call: RealtimeToolCall,
        now: Date = .now
    ) -> RealtimeToolResponse {
        guard call.name == Self.currentLocalTimeName else {
            return RealtimeToolResponse(
                callId: call.id,
                name: call.name,
                response: [
                    "ok": .bool(false),
                    "error": .string("unsupported_tool")
                ]
            )
        }

        guard case let .string(rawIdentifier) = call.arguments["timeZone"],
              !rawIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return RealtimeToolResponse(
                callId: call.id,
                name: call.name,
                response: [
                    "ok": .bool(false),
                    "error": .string("invalid_arguments")
                ]
            )
        }
        let requestedIdentifier = rawIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let timeZone = TimeZone(identifier: requestedIdentifier) else {
            return RealtimeToolResponse(
                callId: call.id,
                name: call.name,
                response: [
                    "ok": .bool(false),
                    "error": .string("invalid_time_zone")
                ]
            )
        }

        let natural = DateFormatter()
        natural.locale = Locale(identifier: "zh_CN")
        natural.timeZone = timeZone
        natural.dateFormat = "yyyy-MM-dd EEEE HH:mm:ss"

        let iso = ISO8601DateFormatter()
        iso.timeZone = timeZone
        iso.formatOptions = [.withInternetDateTime]

        return RealtimeToolResponse(
            callId: call.id,
            name: call.name,
            response: [
                "ok": .bool(true),
                "timeZone": .string(timeZone.identifier),
                "localTime": .string(natural.string(from: now)),
                "iso8601": .string(iso.string(from: now))
            ]
        )
    }
}
