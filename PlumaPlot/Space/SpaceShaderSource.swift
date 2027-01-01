//
//  SpaceShaderSource.swift
//  PlumaPlot
//

/// Draws surfaces with light and lines on them, and lines and points as wide as on the 2D graph.
nonisolated enum SpaceShaderSource {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Frame {
        float4x4 matrix;
        // A place, or only a direction if the last number is zero.
        float4 viewer;
        float3 right;
        float3 up;
        // In pixels.
        float2 size;
        // Pixels for each unit of the cube, in the middle.
        float scale;
    };

    static float3 towardsViewer(float3 unit, constant Frame &frame) {
        return normalize(frame.viewer.xyz - frame.viewer.w * unit);
    }

    // From the cube a mesh was calculated for to the one that is shown.
    struct Move {
        float3 shift;
        float zoom;
    };

    // MARK: Surfaces

    struct Vertex {
        float3 position;
        float3 normal;
        float2 inputs;
    };

    struct Surface {
        Move move;
        float4 color;
        float4 lineColor;
        // Where lines are, in units of the cube, and which axes have some.
        float3 lineStart;
        float lineSpacing;
        float3 lineAxes;
        // The same for the variables of the surface.
        float2 lineInputs;
        float lineWidth;
        // Solid, dashed or dotted.
        int lineStyle;
        int isSolid;
        // Moves it on screen, in pixels.
        float2 offset;
    };

    struct SurfacePoint {
        float4 position [[position]];
        float edges [[clip_distance]] [6];
        float3 unit;
        float3 normal;
        float2 inputs;
    };

    struct SurfaceFragment {
        float4 position [[position]];
        float3 unit;
        float3 normal;
        float2 inputs;
    };

    vertex SurfacePoint surfaceVertex(
        uint index [[vertex_id]], const device Vertex *vertices [[buffer(0)]],
        constant Frame &frame [[buffer(1)]], constant Surface &surface [[buffer(2)]]
    ) {
        const device Vertex &corner = vertices[index];
        SurfacePoint point;
        point.unit = corner.position * surface.move.zoom + surface.move.shift;
        point.position = frame.matrix * float4(point.unit, 1);
        point.position.xy += 2 * surface.offset / frame.size * point.position.w;
        point.normal = corner.normal;
        point.inputs = corner.inputs;
        // An older mesh can be larger than the cube.
        for (int axis = 0; axis < 3; axis++) {
            point.edges[2 * axis] = 1.0001 - point.unit[axis];
            point.edges[2 * axis + 1] = 1.0001 + point.unit[axis];
        }
        return point;
    }

    // How much of a pixel is on a line. Lines are at whole numbers of `place`, and `along` goes along them.
    static float lineCover(float place, float along, float width, int style) {
        float change = max(fwidth(place), 1e-9);
        float distance = abs(fract(place - 0.5) - 0.5) / change;
        float cover = saturate(width / 2 + 0.5 - distance);
        if (style > 0) {
            float unit = max(width, 1.5);
            float period = style == 1 ? 6 * unit : 3 * unit;
            float cell = 1 / max(fwidth(along), 1e-9);
            float count = exp2(round(log2(max(cell / period, 1.0))));
            float part = abs(fract(along * count - 0.5) - 0.5) * cell / count;
            if (style == 1) {
                cover *= saturate(cell / count / 4 + 0.5 - part);
            } else {
                cover = saturate(0.65 * unit + 0.5 - length(float2(distance, part)));
            }
        }
        // Lines that are too close to each other would only darken the surface.
        return cover * smoothstep(1.5 * width, 4 * width + 2, 1 / change);
    }

    fragment float4 surfaceFragment(
        SurfaceFragment point [[stage_in]], constant Frame &frame [[buffer(1)]],
        constant Surface &surface [[buffer(2)]]
    ) {
        float3 toViewer = towardsViewer(point.unit, frame);
        float3 face = normalize(cross(dfdx(point.unit), dfdy(point.unit)));
        if (dot(face, toViewer) < 0) face = -face;
        float3 normal = length_squared(point.normal) > 0.25 ? normalize(point.normal) : face;
        // Both sides are lit from the front.
        if (dot(normal, face) < 0) normal = -normal;

        float cover = 0;
        float3 places = (point.unit - surface.lineStart) / surface.lineSpacing;
        for (int axis = 0; axis < 3; axis++) {
            if (surface.lineAxes[axis] == 0) continue;
            int first = (axis + 1) % 3, second = (axis + 2) % 3;
            // Lines go in the direction the surface has across the axis.
            float along = abs(normal[second]) > abs(normal[first]) ? places[first] : places[second];
            float steepness = sqrt(saturate(1 - normal[axis] * normal[axis]));
            cover = max(cover, smoothstep(0.02, 0.12, steepness)
                * lineCover(places[axis], along, surface.lineWidth, surface.lineStyle));
        }
        if (surface.lineInputs.x > 0) {
            float along = surface.lineAxes.z > 0 ? places.z : point.inputs.y;
            cover = max(cover, lineCover(point.inputs.x, along, surface.lineWidth, surface.lineStyle));
        }
        if (surface.lineInputs.y > 0) {
            cover = max(cover, lineCover(
                point.inputs.y, point.inputs.x, surface.lineWidth, surface.lineStyle
            ));
        }

        // From above the viewer's left shoulder.
        float3 light = normalize(toViewer + 0.7 * frame.up - 0.5 * frame.right);
        float brightness = 0.5 + 0.5 * dot(normal, light);
        float3 color = surface.color.rgb * mix(0.5, 1.04, brightness);
        float shine = pow(saturate(dot(normal, normalize(light + toViewer))), 48.0);
        color += 0.12 * shine;
        color = mix(color, surface.lineColor.rgb, cover * surface.lineColor.a);
        float opacity = 1;
        if (surface.isSolid) {
            // Its outline is denser, as it would be with fog inside.
            float slant = 1 - abs(dot(normal, toViewer));
            opacity = max(mix(0.26, 0.5, slant * slant), 0.75 * cover);
        }
        return float4(saturate(color) * opacity, opacity);
    }

    // MARK: Lines and points

    struct Segment {
        float3 start;
        float3 end;
        // How long the line is until there, in units of the cube.
        float startLength;
        float endLength;
    };

    struct Line {
        Move move;
        float4 color;
        // Inside of a ring.
        float4 fill;
        float radius;
        // The width of a ring, or zero.
        float ring;
        int style;
        // How far to move it towards the viewer, to be on top of a surface.
        float lift;
    };

    struct LinePoint {
        float4 position [[position]];
        float2 place [[sample_no_perspective]];
        float length [[flat]];
        float start [[flat]];
        float scale [[flat]];
    };

    static float depth(float3 unit, constant Frame &frame, float lift) {
        float4 clip = frame.matrix * float4(unit + lift * towardsViewer(unit, frame), 1);
        return clip.z / clip.w;
    }

    vertex LinePoint lineVertex(
        uint corner [[vertex_id]], uint index [[instance_id]],
        const device Segment *segments [[buffer(0)]], constant Frame &frame [[buffer(1)]],
        constant Line &line [[buffer(2)]]
    ) {
        const device Segment &segment = segments[index];
        float3 start = segment.start * line.move.zoom + line.move.shift;
        float3 end = segment.end * line.move.zoom + line.move.shift;
        LinePoint point;
        point.position = float4(2, 2, 2, 1);
        point.place = 0;
        point.length = 0;
        point.start = 0;
        point.scale = 1;

        // Only the part in the cube.
        float low = 0, high = 1;
        for (int axis = 0; axis < 3; axis++) {
            float change = end[axis] - start[axis];
            if (abs(change) < 1e-12) {
                if (abs(start[axis]) > 1.0001) return point;
                continue;
            }
            float one = (-1.0001 - start[axis]) / change, other = (1.0001 - start[axis]) / change;
            low = max(low, min(one, other));
            high = min(high, max(one, other));
        }
        if (low > high) return point;
        float3 first = mix(start, end, low), last = mix(start, end, high);

        float4 firstClip = frame.matrix * float4(first, 1), lastClip = frame.matrix * float4(last, 1);
        float2 halfSize = frame.size / 2;
        float2 a = firstClip.xy / firstClip.w * halfSize, b = lastClip.xy / lastClip.w * halfSize;
        float pixelLength = distance(a, b);
        float2 along = pixelLength > 1e-4 ? (b - a) / pixelLength : float2(1, 0);
        float2 across = float2(-along.y, along.x);
        float reach = line.radius + 1;
        bool isEnd = corner & 1;
        float side = corner & 2 ? 1 : -1;
        float2 pixel = (isEnd ? b + reach * along : a - reach * along) + side * reach * across;
        point.position = float4(pixel / halfSize, depth(isEnd ? last : first, frame, line.lift), 1);
        point.place = float2(isEnd ? pixelLength + reach : -reach, side * reach);
        point.length = pixelLength;
        float startLength = mix(segment.startLength, segment.endLength, low);
        float endLength = mix(segment.startLength, segment.endLength, high);
        point.start = startLength * line.move.zoom * frame.scale;
        // Perspective and slant make it shorter on screen.
        point.scale = pixelLength > 1e-4
            ? (endLength - startLength) * line.move.zoom * frame.scale / pixelLength : 1;
        return point;
    }

    fragment float4 lineFragment(
        LinePoint point [[stage_in]], uint sample [[sample_id]], constant Line &line [[buffer(2)]]
    ) {
        float beyond = point.place.x - clamp(point.place.x, 0.0, point.length);
        float distance = length(float2(beyond, point.place.y));
        if (distance > line.radius) discard_fragment();
        if (line.style > 0) {
            float unit = max(2 * line.radius, 1.5);
            float dash = line.style == 1 ? 3 * unit : 0;
            float period = line.style == 1 ? 6 * unit : 2.5 * unit;
            float place = point.start + point.place.x * point.scale;
            place -= period * floor(place / period);
            float gap = max(0.0, min(place - dash, period - place));
            if (length(float2(gap, point.place.y)) > line.radius) discard_fragment();
        }
        float4 color = line.ring > 0 && distance < line.radius - line.ring ? line.fill : line.color;
        return float4(color.rgb * color.a, color.a);
    }
    """
}
