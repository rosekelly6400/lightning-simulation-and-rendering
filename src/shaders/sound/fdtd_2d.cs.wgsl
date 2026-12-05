struct Uniforms {
    // populate uniform data here
    micpos: vec2<i32>,
    dims: vec2<i32>,
    kv: f32,
    kp: f32,
    numiters: u32,
    numsources: u32,
    sourceDims: vec2<u32>
};

struct Source {
    pos: vec2<i32>,
    pressure: f32,
    time: i32,
};


@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var<storage, read_write> sources: array<Source>;
@group(0) @binding(2) var<storage, read_write> pressures: array<vec4<f32>>; // px, py, p _
@group(0) @binding(3) var<storage, read_write> velocities: array<vec2<f32>>; // vx, vy
@group(0) @binding(4) var<storage, read_write> solids: array<vec2<f32>>; //  <solid (0 - air, 1 - solid), absorption (Y = (1-R)/((1+R)*rho*c)). R=1: rigid, R=0: fully absorbing>
@group(0) @binding(5) var<storage, read_write> recording: array<f32>;
@group(0) @binding(6) var<storage, read_write> stepcounter: vec4<u32>;
@group(0) @binding(7) var<storage, read_write> pml: array<f32>;

// get pml things
fn a_vx(x: i32) -> f32 { return pml[x]; }
fn b_vx(x: i32) -> f32 { return pml[uniforms.dims.x + x]; }
fn a_px(x: i32) -> f32 { return pml[2 * uniforms.dims.x + x]; }
fn b_px(x: i32) -> f32 { return pml[3 * uniforms.dims.x + x]; }
fn a_vy(y: i32) -> f32 { return pml[4 * uniforms.dims.x + y]; }
fn b_vy(y: i32) -> f32 { return pml[4 * uniforms.dims.x + uniforms.dims.y + y]; }
fn a_py(y: i32) -> f32 { return pml[4 * uniforms.dims.x + 2 * uniforms.dims.y + y]; }
fn b_py(y: i32) -> f32 { return pml[4 * uniforms.dims.x + 3 * uniforms.dims.y + y]; }

fn get_2d_idx(x:i32, y:i32)->u32
{
    return u32(x + y * uniforms.dims.x);
}

fn get_face_vb(idx1: u32, idx2: u32) -> f32 {
    let solid1 = solids[idx1];
    let solid2 = solids[idx2];
    if (solid1.x > 0.5 && solid2.x < 0.5) 
    { return solid1.y * pressures[idx2].z; }  // ground on the + side
    if (solid2.x > 0.5 && solid1.x < 0.5) 
    { return -solid2.y * pressures[idx1].z; }  // ground on the - side
    return 0.0; // air-air or solid-solid medium
}

// check to see that elements are sorted but no biggie if not, we may want to make an atomic counter in the gpu side at some point bc it currently checks the whole sound buffer
@compute @workgroup_size(256)
fn inject_sound_in_grid(@builtin(global_invocation_id) g: vec3<u32>)
{
    // Injects each source as a 2D gaussian kernel centered on source.pos.
    // sourceDims = kernel footprint in cells (x, y). Footprint is (2*(dim/2) + 1) cells wide so it is
    // always centered on a cell; a dim of 0 or 1 gives a single cell (original point-source behavior).
    // The kernel is truncated at +-3 sigma and normalized so the total injected pressure == source.pressure
    // (cells outside the grid are excluded from the normalization, so nothing is lost at the edges).

    let i = u32(g.x);

    // see if we are in the range
    if (i >= uniforms.numsources) {return;}
    let source = sources[i];

    // check the time, if the time is not rn, then return.
    if (u32(source.time) != stepcounter[0]) {return;}

    // check to see if the source center is within bounds
    if (source.pos.x < 0 || source.pos.x >= uniforms.dims.x || source.pos.y < 0 || source.pos.y >= uniforms.dims.y) {return;}

    let hx = i32(uniforms.sourceDims.x / 2u);
    let hy = i32(uniforms.sourceDims.y / 2u);
    let sx = max(f32(hx), 1.0) / 3.0;   // sigma in cells
    let sy = max(f32(hy), 1.0) / 3.0;
    let inv2sx2 = 1.0 / (2.0 * sx * sx);
    let inv2sy2 = 1.0 / (2.0 * sy * sy);

    // pass 1: sum of the in-bounds weights for normalization
    var wsum = 0.0;
    for (var dy = -hy; dy <= hy; dy++) {
        let y = source.pos.y + dy;
        if (y < 0 || y >= uniforms.dims.y) { continue; }
        for (var dx = -hx; dx <= hx; dx++) {
            let x = source.pos.x + dx;
            if (x < 0 || x >= uniforms.dims.x) { continue; }
            wsum += exp(-(f32(dx * dx) * inv2sx2 + f32(dy * dy) * inv2sy2));
        }
    }

    // pass 2: add the weighted pressure to each cell
    for (var dy = -hy; dy <= hy; dy++) {
        let y = source.pos.y + dy;
        if (y < 0 || y >= uniforms.dims.y) { continue; }
        for (var dx = -hx; dx <= hx; dx++) {
            let x = source.pos.x + dx;
            if (x < 0 || x >= uniforms.dims.x) { continue; }

            let w = exp(-(f32(dx * dx) * inv2sx2 + f32(dy * dy) * inv2sy2)) / wsum;
            let cellp = source.pressure * w;

            let p_idx = get_2d_idx(x, y);
            var pressure = pressures[p_idx];
            pressure.x += cellp * 0.5; // divide pressure up into 2 per axis
            pressure.y += cellp * 0.5;
            pressure.z += cellp;       // total pressure
            pressures[p_idx] = pressure;
        }
    }
}

@compute @workgroup_size(32, 32)
fn update_velocities(@builtin(global_invocation_id) g: vec3<u32>)
{
    let x = i32(g.x);
    let y = i32(g.y);
    // check to see if idx in bounds
    if ( x >= uniforms.dims.x || y >= uniforms.dims.y) {return;}

    // velocity update

    let xy = get_2d_idx(x, y);
    var v = velocities[xy];
    // todo: integrate with pml later
    if (x > 0) {
        let xm1y = get_2d_idx(x - 1, y);
        let dpdx = pressures[xy].z - pressures[xm1y].z;
        let bx = max(solids[xy].x, solids[xm1y].x);
        let vbx = get_face_vb(xy, xm1y);
        v.x = (1.0 - bx) * (a_vx(x) * v.x - b_vx(x) * dpdx * uniforms.kv) + bx * vbx;
    }

    if (y > 0)
    {
        let xym1 = get_2d_idx(x, y - 1);
        let dpdy = pressures[xy].z - pressures[xym1].z;
        let by = max(solids[xy].x, solids[xym1].x);
        let vby = get_face_vb(xy, xym1);
        v.y = (1.0 - by) * (a_vy(y) * v.y - b_vy(y) * dpdy * uniforms.kv) + by * vby;
    }

    // write
    velocities[xy] = v;
}

@compute @workgroup_size(32, 32)
fn update_pressures(@builtin(global_invocation_id) g: vec3<u32>)
{
    let x = i32(g.x);
    let y = i32(g.y);
    if (x >= uniforms.dims.x || y >= uniforms.dims.y) { return; }

    let xy = get_2d_idx(x, y);
    let v = velocities[xy];  // cell's left (x) and bottom (y) faces
    var p = pressures[xy];

    // right and top faces live in the next cell; the domain edge is a wall, so 0
    var vr = 0.0;
    var vu = 0.0;
    if (x + 1 < uniforms.dims.x) { vr = velocities[get_2d_idx(x + 1, y)].x; }
    if (y + 1 < uniforms.dims.y) { vu = velocities[get_2d_idx(x, y + 1)].y; }

    p.x = a_px(x) * p.x - b_px(x) * uniforms.kp * (vr - v.x);
    p.y = a_py(y) * p.y - b_py(y) * uniforms.kp * (vu - v.y);
    p.z = p.x + p.y;
    pressures[xy] = p;
}

@compute @workgroup_size(1)
fn record(@builtin(global_invocation_id) g: vec3<u32>)
{
    let step = stepcounter[0];
    var xy_idx = get_2d_idx(uniforms.micpos.x, uniforms.micpos.y);
    if (step < uniforms.numiters) {
        recording[step] = pressures[xy_idx].z;
    }
    stepcounter[0] += 1;
}