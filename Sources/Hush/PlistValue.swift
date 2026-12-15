import Foundation

enum PlistValue {
    static func isBoolean(_ value: Any) -> Bool {
        CFGetTypeID(value as CFTypeRef) == CFBooleanGetTypeID()
    }

    static func boolean(_ value: Any) -> Bool? {
        guard isBoolean(value) else { return nil }
        return CFBooleanGetValue((value as! CFBoolean))
    }

    static func integer(_ value: Any) -> Int? {
        guard !isBoolean(value), let number = value as? NSNumber else { return nil }
        return number.intValue
    }

    static func dictionary(_ value: Any) -> [String: Any]? {
        value as? [String: Any]
    }

    static func decode(_ data: Data) throws -> Any {
        try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
    }

    static func encode(_ value: Any, format: PropertyListSerialization.PropertyListFormat = .binary) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: value, format: format, options: 0)
    }
}
