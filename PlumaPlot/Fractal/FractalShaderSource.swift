//
//  FractalShaderSource.swift
//  PlumaPlot
//

import Foundation

/// What the graphics chip runs. Not in files of its own, which could only be built with Xcode's separate
/// Metal toolchain.
nonisolated enum FractalShaderSource {
    /// Like `FractalSet.escape` for z² + c.
    static let classic = numbers + """

        // Leaves out points at the edge, which are too close for single precision.
        inline bool isInLargestParts(float x, float y) {
            float ySquared = y * y;
            if ((x + 1) * (x + 1) + ySquared <= 0.0625f - 1e-5f) { return true; }
            float q = (x - 0.25f) * (x - 0.25f) + ySquared;
            return q < 4 && q * (q + (x - 0.25f)) <= 0.25f * ySquared - 1e-5f;
        }

        """ + kernel("""
            float2 earlierRe = re, earlierIm = im;
            int steps = !parameters.isJulia && isInLargestParts(re.x, im.x) ? 0 : parameters.steps;
            for (int step = 0; step < steps; step++) {
                float2 reSquared = product(re, re), imSquared = product(im, im);
                float distanceSquared = reSquared.x + imSquared.x;
                if (distanceSquared > 65536) {
                    float time = max(0.0f, float(step) + 1 - log2(log2(distanceSquared) / 16));
                    color = colors[colorIndex(time, 0)];
                    break;
                }
                im = sum(2 * product(re, im), cIm);
                re = sum(sum(reSquared, -imSquared), cRe);
                if (all(re == earlierRe) && all(im == earlierIm)) { break; }
                if (step == nextCheckpoint) {
                    earlierRe = re;
                    earlierIm = im;
                    nextCheckpoint *= 2;
                }
            }
        """)

    /// Like `FractalProgram.escape`. Only made of the program's steps, never of text that was typed.
    static func source(for program: FractalProgram) -> String {
        let steps = program.steps.enumerated().map { index, step in
            "    Value v\(index + 2) = \(expression(for: step));\n"
        }
        return numbers + functions + """

            inline Value next(Value v0, Value v1) {
            \(steps.joined())    return v\(program.result);
            }

            constant bool settles = \(program.settlingFactor != nil);
            constant float2 settlingFactor = \(literal(program.settlingFactor ?? 1));
            constant float farAway = \(exp2(FractalProgram.farAway));

            """ + formulaKernel
    }

    private static func expression(for step: FractalProgram.Step) -> String {
        switch step {
        case .constant(let value): "Value { \(literal(value.re)), \(literal(value.im)) }"
        case .add(let a, let b): "add(v\(a), v\(b))"
        case .subtract(let a, let b): "subtract(v\(a), v\(b))"
        case .multiply(let a, let b): "multiply(v\(a), v\(b))"
        case .square(let a): "square(v\(a))"
        case .divide(let a, let b): "divide(v\(a), v\(b))"
        case .negate(let a): "negate(v\(a))"
        case .conjugate(let a): "conjugate(v\(a))"
        case .real(let a): "realPart(v\(a))"
        case .imaginary(let a): "imaginaryPart(v\(a))"
        case .absolute(let a): "absolute(v\(a))"
        case .absoluteReal(let a): "absoluteReal(v\(a))"
        case .squareRoot(let a): "squareRoot(v\(a))"
        case .exponential(let a): "exponential(v\(a))"
        case .logarithm(let a): "logarithm(v\(a))"
        case .power(let a, let b): "power(v\(a), v\(b))"
        case .sine(let a): "sine(v\(a))"
        case .cosine(let a): "cosine(v\(a))"
        case .tangent(let a): "tangent(v\(a))"
        }
    }

    /// Exactly the two halves of the number.
    private static func literal(_ value: Double) -> String {
        let halves = FractalShader.halves(value)
        return "float2(as_type<float>(\(halves.x.bitPattern)u), as_type<float>(\(halves.y.bitPattern)u))"
    }

    /// One divided by the factorial of each number, with the signs of the series of sine and cosine.
    private static func terms(_ numbers: Int...) -> String {
        numbers.map { number in
            let factorial = (1...number).reduce(1.0) { $0 * Double($1) }
            return literal((number / 2 % 2 == 0 ? 1 : -1) / factorial)
        }.joined(separator: ", ")
    }

    private static let numbers = """
        #include <metal_stdlib>
        using namespace metal;

        struct Parameters {
            float2 left, top, acrossRe, acrossIm, downRe, downIm, cRe, cIm, startRe, startIm;
            int isJulia, steps, columns, firstRow;
        };

        // A number is the sum of two, the second of which is what the first had to round off.

        inline float2 sum(float2 a, float2 b) {
            float high = a.x + b.x;
            float rest = high - a.x;
            float low = (a.x - (high - rest)) + (b.x - rest) + a.y + b.y;
            float result = high + low;
            return float2(result, low - (result - high));
        }

        inline float2 product(float2 a, float2 b) {
            float high = a.x * b.x;
            float low = fma(a.x, b.x, -high) + a.x * b.y + a.y * b.x;
            float result = high + low;
            return float2(result, low - (result - high));
        }

        """

    /// Complex numbers, with the names of the steps.
    private static let functions = """

        struct Value { float2 re, im; };

        inline float2 quotient(float2 a, float2 b) {
            float high = a.x / b.x;
            float2 rest = sum(a, -product(float2(high, 0), b));
            return sum(float2(high, 0), float2(rest.x / b.x, 0));
        }

        inline float2 root(float2 a) {
            if (a.x <= 0) { return float2(0); }
            float high = sqrt(a.x);
            float2 rest = sum(a, -product(float2(high, 0), float2(high, 0)));
            return sum(float2(high, 0), float2(rest.x / (2 * high), 0));
        }

        // A power of 2 to multiply a value with, so that its square isn't too large or small. It has to be exact, or
        // the second half of the product is lost. Not all chips have an exact exp2.
        inline float scale(Value a) {
            float size = max(abs(a.re.x), abs(a.im.x));
            return size == 0 ? 1 : ldexp(1.0f, -clamp(ilogb(size), -120, 120));
        }

        inline Value add(Value a, Value b) { return Value { sum(a.re, b.re), sum(a.im, b.im) }; }
        inline Value subtract(Value a, Value b) { return Value { sum(a.re, -b.re), sum(a.im, -b.im) }; }

        inline Value multiply(Value a, Value b) {
            return Value {
                sum(product(a.re, b.re), -product(a.im, b.im)), sum(product(a.re, b.im), product(a.im, b.re))
            };
        }

        inline Value square(Value a) {
            return Value { sum(product(a.re, a.re), -product(a.im, a.im)), 2 * product(a.re, a.im) };
        }

        inline Value divide(Value a, Value b) {
            float factor = scale(b);
            float2 re = b.re * factor, im = b.im * factor;
            float2 size = sum(product(re, re), product(im, im));
            return Value {
                quotient(sum(product(a.re, re), product(a.im, im)), size) * factor,
                quotient(sum(product(a.im, re), -product(a.re, im)), size) * factor
            };
        }

        inline Value negate(Value a) { return Value { -a.re, -a.im }; }
        inline Value conjugate(Value a) { return Value { a.re, -a.im }; }
        inline Value realPart(Value a) { return Value { a.re, float2(0) }; }
        inline Value imaginaryPart(Value a) { return Value { a.im, float2(0) }; }
        inline Value absoluteReal(Value a) { return Value { a.re.x < 0 ? -a.re : a.re, float2(0) }; }

        inline Value absolute(Value a) {
            float factor = scale(a);
            float2 re = a.re * factor, im = a.im * factor;
            return Value { root(sum(product(re, re), product(im, im))) / factor, float2(0) };
        }

        inline Value squareRoot(Value a) {
            float2 larger = root(sum(absolute(a).re, absoluteReal(a).re) * 0.5f);
            if (larger.x == 0) { return Value { float2(0), float2(0) }; }
            float2 im = a.im.x < 0 ? -a.im : a.im;
            float2 smaller = quotient(im, 2 * larger);
            float side = a.im.x < 0 ? -1 : 1;
            return a.re.x >= 0 ? Value { larger, side * smaller } : Value { smaller, side * larger };
        }

        // Functions of real numbers. The chip's own only have single precision.

        constant float2 ln2 = \(literal(log(2)));
        // Short enough that multiples of it are exact, and what is missing from it.
        constant float ln2Start = 0.693115234375f;
        constant float2 ln2Rest = \(literal(log(2) - 0.693115234375));
        constant float2 pi = \(literal(.pi));
        constant float2 sixth = \(literal(1.0 / 6));
        // Of the series, from the last to the first. Single precision is enough for the ones after.
        constant float2 sineTerms[] = { \(terms(9, 7, 5, 3)) };
        constant float2 cosineTerms[] = { \(terms(10, 8, 6, 4, 2)) };

        // e to the power of a number within 0.35, minus 1.
        inline float2 growth(float2 a) {
            // Of a 16th, for which the series is short.
            float2 part = a / 16, squared = product(part, part);
            float rest = squared.x * squared.x * (1 / 24.0f + part.x * (1 / 120.0f + part.x / 720));
            float2 result = sum(
                sum(part, squared / 2), sum(product(product(squared, part), sixth), float2(rest, 0))
            );
            for (int i = 0; i < 4; i++) { result = sum(2 * result, product(result, result)); }
            return result;
        }

        inline float2 exponential(float2 a) {
            if (a.x > 89) { return float2(INFINITY, 0); }
            if (a.x < -104) { return float2(0); }
            float doublings = rint(a.x / ln2.x);
            float2 rest = sum(
                sum(a, float2(-doublings * ln2Start, 0)), -product(float2(doublings, 0), ln2Rest)
            );
            return ldexp(sum(float2(1, 0), growth(rest)), int2(int(doublings)));
        }

        inline float2 logarithm(float2 a) {
            if (a.x <= 0) { return float2(-INFINITY, 0); }
            int doublings;
            if (frexp(a.x, doublings) < M_SQRT1_2_F) { doublings -= 1; }
            float2 part = ldexp(a, int2(-doublings));
            float guess = precise::log(part.x);
            // How much larger the number is than e to the power of the guess, as a share.
            float2 missing = sum(
                sum(part, float2(-1, 0)), product(part, growth(float2(-guess, 0)))
            );
            missing.y -= missing.x * missing.x / 2;
            return sum(product(float2(doublings, 0), ln2), sum(float2(guess, 0), missing));
        }

        struct Pair { float2 sine, cosine; };

        inline Pair circular(float2 a) {
            // Neighboring numbers are too far apart for more.
            if (!(abs(a.x) < 1e6f)) {
                return Pair { float2(precise::sin(a.x), 0), float2(precise::cos(a.x), 0) };
            }
            float quarters = rint(a.x / (pi.x / 2));
            float2 rest = sum(a, -product(float2(quarters, 0), pi / 2)), squared = product(rest, rest);
            float x = squared.x;
            float2 sine = float2(
                x * (-1 / 39916800.0f + x * (1 / 6227020800.0f - x / 1307674368000.0f)), 0
            );
            for (int i = 0; i < 4; i++) { sine = product(squared, sum(sineTerms[i], sine)); }
            sine = sum(rest, product(rest, sine));
            float2 cosine = float2(
                x * (1 / 479001600.0f + x * (-1 / 87178291200.0f + x / 20922789888000.0f)), 0
            );
            for (int i = 0; i < 5; i++) { cosine = product(squared, sum(cosineTerms[i], cosine)); }
            cosine = sum(float2(1, 0), cosine);
            switch (int(quarters) & 3) {
                case 0: return Pair { sine, cosine };
                case 1: return Pair { cosine, -sine };
                case 2: return Pair { -sine, -cosine };
                default: return Pair { -cosine, sine };
            }
        }

        inline Pair hyperbolic(float2 a) {
            float2 power = exponential(a.x < 0 ? -a : a), inverse = quotient(float2(1, 0), power);
            Pair result = { sum(power, -inverse) / 2, sum(power, inverse) / 2 };
            if (a.x < 0) { result.sine = -result.sine; }
            // The two would be almost the same.
            if (abs(a.x) < 0.3f) {
                float2 more = growth(a);
                result.sine = sum(more, quotient(more, sum(float2(1, 0), more))) / 2;
            }
            return result;
        }

        inline float2 angle(Value a) {
            if (a.im.x == 0) { return a.re.x < 0 ? pi : float2(0); }
            float factor = scale(a);
            float2 re = a.re * factor, im = a.im * factor;
            float guess = precise::atan2(im.x, re.x);
            // What is left after turning it back by the guess.
            Pair turn = circular(float2(guess, 0));
            float2 missing = sum(product(im, turn.cosine), -product(re, turn.sine));
            return sum(float2(guess, 0), float2(missing.x / length(float2(re.x, im.x)), 0));
        }

        inline Value exponential(Value a) {
            float2 size = exponential(a.re);
            if (a.im.x == 0) { return Value { size, float2(0) }; }
            Pair turn = circular(a.im);
            return Value { product(size, turn.cosine), product(size, turn.sine) };
        }

        inline Value logarithm(Value a) { return Value { logarithm(absolute(a).re), angle(a) }; }

        inline Value power(Value a, Value b) {
            if (b.re.x == 0 && b.im.x == 0) { return Value { float2(1, 0), float2(0) }; }
            if (a.re.x == 0 && a.im.x == 0 && b.re.x > 0) { return a; }
            return exponential(multiply(b, logarithm(a)));
        }

        inline Value sine(Value a) {
            Pair re = circular(a.re), im = hyperbolic(a.im);
            return Value { product(re.sine, im.cosine), product(re.cosine, im.sine) };
        }

        inline Value cosine(Value a) {
            Pair re = circular(a.re), im = hyperbolic(a.im);
            return Value { product(re.cosine, im.cosine), -product(re.sine, im.sine) };
        }

        inline Value tangent(Value a) {
            float2 height = abs(a.im.x) > 20 ? float2(a.im.x < 0 ? -20 : 20, 0) : a.im;
            Pair re = circular(2 * a.re), im = hyperbolic(2 * height);
            float2 size = sum(re.cosine, im.cosine);
            return Value { quotient(re.sine, size), quotient(im.sine, size) };
        }

        """

    /// Finds the color of each point.
    /// - Parameter loop: Repeats the formula for the point `re`, `im` with the c of `cRe`, `cIm`, and sets
    ///   `color` if it escapes.
    private static func kernel(_ loop: String) -> String {
        """

        // Like FractalPalette.index.
        inline int colorIndex(float time, float turn) {
            return int(((sqrt(time + 4) - 2) * 0.2f + turn) * 2048) & 2047;
        }

        kernel void fractal(
            device uint *pixels [[buffer(0)]],
            constant Parameters &parameters [[buffer(1)]],
            device const uint *colors [[buffer(2)]],
            uint2 position [[thread_position_in_grid]]
        ) {
            int row = int(position.y) + parameters.firstRow;
            float2 across = float2(float(position.x) + 0.5f, 0), down = float2(float(row) + 0.5f, 0);
            float2 re = sum(
                parameters.left, sum(product(across, parameters.acrossRe), product(down, parameters.downRe))
            );
            float2 im = sum(
                parameters.top, sum(product(across, parameters.acrossIm), product(down, parameters.downIm))
            );
            float2 cRe = parameters.isJulia ? parameters.cRe : re;
            float2 cIm = parameters.isJulia ? parameters.cIm : im;

            uint color = 0;
            int nextCheckpoint = 8;
        \(loop)
            pixels[row * parameters.columns + int(position.x)] = color;
        }
        """
    }

    private static let formulaKernel = """

        inline float levelOf(float progress) {
            return isnan(progress)
                ? log2(120.0f) : log2(min(120.0f, max(1.0f, log2(progress))));
        }

        inline float sizeSquared(Value a) { return a.re.x * a.re.x + a.im.x * a.im.x; }

        inline Value step(Value z, Value c) {
            // Its powers would be too large. The rest of the formula makes no difference there.
            if (settles && max(abs(z.re.x), abs(z.im.x)) > farAway) {
                return Value { product(z.re, settlingFactor), product(z.im, settlingFactor) };
            }
            return next(z, c);
        }

        """ + kernel("""
            Value z = { re, im }, c = { cRe, cIm };
            if (!parameters.isJulia) { z = next(Value { parameters.startRe, parameters.startIm }, c); }
            Value earlier = z;
            float progress = settles ? 0 : sizeSquared(z), last = 0;
            for (int count = 0; count < parameters.steps; count++) {
                if (!(progress <= 65536)) {
                    float level = levelOf(progress);
                    float time = float(count) + 1 - (level - 4) / (level - min(4.0f, levelOf(last)));
                    float turn = settles ? precise::atan2(z.im.x, z.re.x) / (2 * M_PI_F) : 0;
                    turn = isnan(turn) ? 0 : turn < 0 ? turn + 1 : turn;
                    color = colors[colorIndex(time, turn)];
                    break;
                }
                last = progress;
                Value earlierZ = z;
                z = step(z, c);
                progress = settles ? 1 / sizeSquared(subtract(z, earlierZ)) : sizeSquared(z);
                if (progress <= 65536 && all(z.re == earlier.re) && all(z.im == earlier.im)) { break; }
                if (count == nextCheckpoint) {
                    earlier = z;
                    nextCheckpoint *= 2;
                }
            }
        """)
}
