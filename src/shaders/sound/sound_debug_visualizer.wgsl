// referenced code from https://github.com/GoogleChromeLabs/your-first-webgpu-app-codelab/blob/main/03-grid-of-squares.html

struct Uniforms
{
    grid: vec2f,
    camerapos: vec2f,
}
struct Source {
    pos: vec2<i32>,
    pressure: f32,
    time: i32,
};


@group(0) @binding(0) var<uniform> uniforms: Uniforms;

// pass in fdtd bindings here
@group(0) @binding(1) var<storage, read> pressures: array<vec4f>;
@group(0) @binding(2) var<storage, read> solid: array<vec2f>;


struct VertexOutput {
    @builtin(position) position: vec4f,
    @location(0) @interpolate(flat) cell: vec2u,
};

@vertex
fn vertexMain(@location(0) position: vec2f,
              @builtin(instance_index) instance: u32) -> VertexOutput {
    let gx = u32(uniforms.grid.x);
    let cell = vec2u(instance % gx, instance / gx);

    // corner = integer cell + 0 or 1, so a shared edge is bit-identical in both neighbors
    let corner = vec2f(cell) + (position + 1.0) * 0.5;

    var output: VertexOutput;
    output.position = vec4f(corner / uniforms.grid * 2.0 - 1.0, 0, 1);
    output.cell = cell;
    return output;
}

@fragment
fn fragmentMain(input: VertexOutput) -> @location(0) vec4f {
    let gx = u32(uniforms.grid.x);
    let c = vec2f(input.cell);

    let coat = 2.f;
    let xbool = c.x <= uniforms.camerapos.x + coat && c.x >= uniforms.camerapos.x - coat;
    let ybool = c.y <= uniforms.camerapos.y + coat && c.y >= uniforms.camerapos.y - coat;
    if (xbool && ybool) { return vec4f(1,0,0,1); }

    let idx = input.cell.y * gx + input.cell.x;   // integer index, no f32 rounding
    let r = (1.f - solid[idx].y * 343.2 * 1.204) / (1.f + solid[idx].y * 343.2 * 1.204);
    if (solid[idx].x != 0) { return vec4f(r,r,r,1); }

    let p = abs(pressures[idx].z);
    return vec4f(vec3f(p),1);   // swap in vec3f(p) when you want to see the field
}