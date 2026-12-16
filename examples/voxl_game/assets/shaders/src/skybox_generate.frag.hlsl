cbuffer Sky_Generate_Params : register(b0, space3)
{
    float4 face_forward;
    float4 face_right;
    float4 face_up;
    float4 player_world_position;
    float4 sun_direction_time;
    float4 cloud_params;
    float4 day_horizon;
    float4 day_zenith;
    float4 night_horizon;
    float4 night_zenith;
    float4 sunset_color;
    float4 sun_color;
    float4 atmosphere_params;
};

struct PS_Input
{
    float4 position : SV_Position;
};

static const float CLOUD_WORLD_SCALE = 256.0;

// -----------------------------------------------------------------------------
// 2D Noise
// -----------------------------------------------------------------------------

float hash21(float2 p)
{
    p = frac(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return frac(p.x * p.y);
}

float noise2(float2 p)
{
    float2 i = floor(p);
    float2 f = frac(p);

    f = f * f * (3.0 - 2.0 * f);

    float a = hash21(i);
    float b = hash21(i + float2(1, 0));
    float c = hash21(i + float2(0, 1));
    float d = hash21(i + float2(1, 1));

    return lerp(
        lerp(a, b, f.x),
        lerp(c, d, f.x),
        f.y
    );
}

float fbm2(float2 p)
{
    float value = noise2(p) * 0.5714286;

    p = p * 2.03 + float2(17.1, 9.2);
    value += noise2(p) * 0.2857143;

    p = p * 2.01 + float2(5.7, 21.4);
    value += noise2(p) * 0.1428571;

    return value;
}

// -----------------------------------------------------------------------------
// Cloud Shape
// -----------------------------------------------------------------------------

float cloud_field(
    float2 cell_center,
    float2 mass_offset,
    float2 detail_offset
)
{
    float cloud_mass = fbm2(
        cell_center * 0.095 + mass_offset
    );

    float cloud_detail = noise2(
        cell_center * 0.23 + detail_offset
    );

    return cloud_mass * 0.78 + cloud_detail * 0.22;
}

// -----------------------------------------------------------------------------
// World-Space Cloud Layer
// -----------------------------------------------------------------------------

float sample_cloud_layer(
    float3 ray,
    float3 player_position,
    float cloud_height,
    float block_scale,
    float2 wind,
    float2 mass_offset,
    float2 detail_offset,
    float threshold,
    out float intersection_distance,
    out float2 cloud_cell
)
{
    intersection_distance = 1e30;
    cloud_cell = float2(0.0, 0.0);

    // All cloud layers are above the camera.
    if (ray.y <= 0.025)
        return 0.0;

    // Cloud height is a distance above the camera.
    float plane_t = (cloud_height * CLOUD_WORLD_SCALE) / ray.y;

    if (plane_t <= 0.0)
        return 0.0;

    intersection_distance = plane_t;

    // Intersect with the cloud plane in world space.
    float3 world_position = player_position + ray * plane_t;

    // Convert world position to cloud coordinates.
    float2 cloud_position = world_position.xz / CLOUD_WORLD_SCALE;

    // Apply cloud movement in world space.
    cloud_position += wind;

    // Quantize into cubic cloud cells.
    cloud_cell = floor(cloud_position * block_scale);

    float2 cell_center = cloud_cell + 0.5;

    float cloud_noise = cloud_field(
        cell_center,
        mass_offset,
        detail_offset
    );

    return step(threshold, cloud_noise);
}

// -----------------------------------------------------------------------------
// Sky Generation
// -----------------------------------------------------------------------------

float4 main(PS_Input input) : SV_Target0
{
    float resolution = max(atmosphere_params.w, 1.0);

    float2 uv = input.position.xy / resolution;

    float2 ndc = float2(
        uv.x * 2.0 - 1.0,
        1.0 - uv.y * 2.0
    );

    float3 ray = normalize(
        face_forward.xyz +
        face_right.xyz * ndc.x +
        face_up.xyz * ndc.y
    );

    float3 player_position = player_world_position.xyz;
    float3 sun_dir = normalize(sun_direction_time.xyz);

    float daylight = smoothstep(-0.10, 0.12, sun_dir.y);

    float twilight = (1.0 - smoothstep(0.015, 0.42, abs(sun_dir.y)))
        * smoothstep(-0.25, 0.02, sun_dir.y);

    // -------------------------------------------------------------------------
    // Sky Gradient
    // -----------------------------------------------------------------------------

    float sky_height = smoothstep(-0.10, 0.72, ray.y);

    float3 day_sky = lerp(day_horizon.rgb, day_zenith.rgb, sky_height);
    float3 night_sky = lerp(night_horizon.rgb, night_zenith.rgb, sky_height);

    float3 color = lerp(night_sky, day_sky, daylight);

    // -------------------------------------------------------------------------
    // Atmosphere
    // -----------------------------------------------------------------------------

    float horizon_scatter = exp(-abs(ray.y) * 8.0);

    float toward_sun = saturate(dot(ray, sun_dir) * 0.5 + 0.5);

    color = lerp(
        color,
        sunset_color.rgb,
        twilight * horizon_scatter * toward_sun * 0.58
    );

    color += float3(0.10, 0.14, 0.22)
        * horizon_scatter
        * atmosphere_params.y
        * (1.0 - daylight) * 0.24;

    // -------------------------------------------------------------------------
    // Sun
    // -----------------------------------------------------------------------------

    float sun_dot = saturate(dot(ray, sun_dir));

    float sun_visibility = smoothstep(-0.10, 0.035, sun_dir.y);

    float sun_disc = smoothstep(0.99955, 0.99988, sun_dot);

    float sun_halo = pow(sun_dot, 48.0) * 0.18
        + pow(sun_dot, 9.0) * 0.055;

    float3 warm_sun = lerp(
        sun_color.rgb,
        sunset_color.rgb,
        twilight * 0.72
    );

    color += warm_sun * (sun_disc * 1.35 + sun_halo) * sun_visibility;

    // -------------------------------------------------------------------------
    // Cloud Settings
    // -----------------------------------------------------------------------------

    float time = sun_direction_time.w;

    float block_scale = max(cloud_params.y, 0.01) * 36.0;

    float cloud_threshold = 0.69 - saturate(cloud_params.w) * 0.24;

    float cloud_opacity = saturate(cloud_params.x);

    // All layers travel in the same direction.
    // Different speeds preserve their independent movement.
    float2 base_wind = float2(1.0, 0.31);

    float2 wind_low = time * cloud_params.z * base_wind;
    float2 wind_middle = time * cloud_params.z * base_wind * 0.78;
    float2 wind_high = time * cloud_params.z * base_wind * 0.55;

    float cloud_horizon = smoothstep(0.025, 0.10, ray.y);

    // -------------------------------------------------------------------------
    // Cloud Lighting
    // -----------------------------------------------------------------------------

    float cloud_light = saturate(dot(ray, sun_dir) * 0.35 + 0.65);

    float3 day_cloud = lerp(
        float3(0.46, 0.53, 0.62),
        float3(1.0, 0.97, 0.91),
        cloud_light
    );

    float3 night_cloud = float3(0.045, 0.060, 0.105)
        * (0.65 + cloud_light * 0.45);

    float3 cloud_color = lerp(
        night_cloud,
        day_cloud,
        daylight
    );

    cloud_color = lerp(
        cloud_color,
        sunset_color.rgb * 0.78,
        twilight * horizon_scatter * 0.65
    );

    float3 high_cloud_color = cloud_color * float3(0.90, 0.96, 1.06);

    // -------------------------------------------------------------------------
    // High Clouds
    // -----------------------------------------------------------------------------

    float high_distance;
    float2 high_cell;

    float high_shape = sample_cloud_layer(
        ray,
        player_position,
        0.56,
        block_scale * 0.72,
        wind_high,
        float2(-17.2, 29.6),
        float2(51.3, -18.2),
        cloud_threshold + 0.045,
        high_distance,
        high_cell
    );

    // -------------------------------------------------------------------------
    // Middle Clouds
    // -----------------------------------------------------------------------------

    float middle_distance;
    float2 middle_cell;

    float middle_shape = sample_cloud_layer(
        ray,
        player_position,
        0.42,
        block_scale * 0.714,
        wind_middle,
        float2(23.4, -5.8),
        float2(12.7, 44.1),
        cloud_threshold + 0.02,
        middle_distance,
        middle_cell
    );

    // -------------------------------------------------------------------------
    // Low Clouds
    // -----------------------------------------------------------------------------

    float low_distance;
    float2 low_cell;

    float low_shape = sample_cloud_layer(
        ray,
        player_position,
        0.30,
        block_scale,
        wind_low,
        float2(7.2, 13.5),
        float2(31.0, 12.0),
        cloud_threshold,
        low_distance,
        low_cell
    );

    // -------------------------------------------------------------------------
    // Select Nearest Cloud Layer
    // -----------------------------------------------------------------------------

    float nearest_distance = 1e30;

    float cloud_visible = 0.0;

    float2 selected_cell = float2(0.0, 0.0);
    float3 selected_cloud_color = cloud_color;

    if (high_shape > 0.5 && high_distance < nearest_distance)
    {
        nearest_distance = high_distance;
        cloud_visible = 1.0;
        selected_cell = high_cell;
        selected_cloud_color = high_cloud_color;
    }

    if (middle_shape > 0.5 && middle_distance < nearest_distance)
    {
        nearest_distance = middle_distance;
        cloud_visible = 1.0;
        selected_cell = middle_cell;
        selected_cloud_color = cloud_color;
    }

    if (low_shape > 0.5 && low_distance < nearest_distance)
    {
        nearest_distance = low_distance;
        cloud_visible = 1.0;
        selected_cell = low_cell;
        selected_cloud_color = cloud_color * 0.91;
    }

    // -------------------------------------------------------------------------
    // Cloud Appearance
    // -----------------------------------------------------------------------------

    float block_variation = lerp(
        0.94,
        1.04,
        hash21(selected_cell)
    );

    selected_cloud_color *= block_variation;

    // -------------------------------------------------------------------------
    // Single Cloud Blend
    // -----------------------------------------------------------------------------

    float cloud_alpha = cloud_visible
        * cloud_horizon
        * cloud_opacity
        * 0.88;

    color = lerp(color, selected_cloud_color, cloud_alpha);

    // -------------------------------------------------------------------------
    // Moon
    // -----------------------------------------------------------------------------

    float3 moon_dir = -sun_dir;

    float moon_dot = saturate(dot(ray, moon_dir));

    float moon_visibility = (1.0 - daylight)
        * smoothstep(-0.10, 0.06, moon_dir.y);

    float moon_disc = smoothstep(0.99970, 0.99991, moon_dot);

    color += float3(0.56, 0.70, 0.92)
        * moon_disc
        * moon_visibility
        * atmosphere_params.z;

    color += float3(0.08, 0.12, 0.20)
        * pow(moon_dot, 20.0)
        * moon_visibility
        * atmosphere_params.z * 0.15;

    // -------------------------------------------------------------------------
    // Stars
    // -----------------------------------------------------------------------------

    float3 star_cell = floor(ray * 260.0);
    float3 star_local = frac(ray * 260.0) - 0.5;

    float star_random = hash21(star_cell.xy + star_cell.z * 17.0);

    float star_shape = 1.0 - smoothstep(
        0.10,
        0.34,
        length(star_local)
    );

    float stars = step(
        1.0 - 0.0035 * saturate(atmosphere_params.x),
        star_random
    )
        * star_shape
        * smoothstep(-0.04, 0.24, ray.y)
        * (1.0 - daylight);

    color += stars * float3(0.72, 0.82, 1.0);

    return float4(color, 1.0);
}
