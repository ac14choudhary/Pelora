#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

enum MathSupport {
    static func clamp(_ value: Double, _ lower: Double, _ upper: Double) -> Double {
        min(max(value, lower), upper)
    }

    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }

    static func easeInOut(_ t: Double) -> Double {
        let x = clamp(t, 0, 1)
        return x * x * (3 - 2 * x)
    }

    static func hypot(_ x: Double, _ y: Double) -> Double {
        #if canImport(Darwin)
        Darwin.hypot(x, y)
        #elseif canImport(Glibc)
        Glibc.hypot(x, y)
        #else
        Musl.hypot(x, y)
        #endif
    }

    static func exp(_ x: Double) -> Double {
        #if canImport(Darwin)
        Darwin.exp(x)
        #elseif canImport(Glibc)
        Glibc.exp(x)
        #else
        Musl.exp(x)
        #endif
    }

    static func sqrt(_ x: Double) -> Double {
        #if canImport(Darwin)
        Darwin.sqrt(x)
        #elseif canImport(Glibc)
        Glibc.sqrt(x)
        #else
        Musl.sqrt(x)
        #endif
    }

    static func sin(_ x: Double) -> Double {
        #if canImport(Darwin)
        Darwin.sin(x)
        #elseif canImport(Glibc)
        Glibc.sin(x)
        #else
        Musl.sin(x)
        #endif
    }

    static func floor(_ x: Double) -> Double {
        #if canImport(Darwin)
        Darwin.floor(x)
        #elseif canImport(Glibc)
        Glibc.floor(x)
        #else
        Musl.floor(x)
        #endif
    }
}
