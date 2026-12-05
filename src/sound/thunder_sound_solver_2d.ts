import { Land_Precomputation } from "../stage/land_precomputation";
import {FDTD} from "./fdtd"
import {FDTD_2D} from "./fdtd_2d"

import { Vec3, vec3, Vec2, vec2, Mat3Arg, mat3 } from "wgpu-matrix";
import { ThunderSound } from "./thunder_sound";
import { assert } from "../utils/util";
import { AudioHandler, bufferFromSamples, audioContext } from "./sound";
import { SIM_TO_METERS } from "./units";

const FLT_ERR = 1e-3;
export class ThunderSoundSolver2D
{
    // wrapper for the fdtd 2d solver, that creates the grid based on the camera position and the position of the thunder
    fdtd: FDTD_2D;

    private mAudioHandler: AudioHandler;
    private mLand: Land_Precomputation;
    private mThunder: ThunderSound;
    private mData?: Float32Array; //  is filled with 0s initially. When this.simulate() is called, it is populated with raw unprocessed sound data. size numiters

    private boltWidthWorld: number = 3.0; // width of pressure in meters acoustic wave is within a few meters or less from lightning channel

    // TRANSFORMS FROM WORLD TO GRID

    private world2gridmat!: Mat3Arg; // maps a point in world space in meters to cellx and celly positions. third point is how far point sits from slice plane. Defined in define_2D_slice
    private gridoriginworld!: Vec3; // world position of bottom left corner cell (0,0)

    // FOR TERRAIN
    
    // terrain height map lookup (the land texture is a square array centered on the world origin)
    private landRowLength = Land_Precomputation.textureRowSize; // 2000
    private landCellSize  = Land_Precomputation.sceneUnitsPerTexel * SIM_TO_METERS; // 50 m per texel

    // extra room in the slice, in meters
    private readonly groundDepth: number = 1; // solid ground kept below the lowest terrain point / mic / source
    private readonly headroom: number = 1; // air kept above the highest terrain point / mic / source

    
    private simulated: boolean = false;


    // TODO: change thunder to a thundersound object at some point
    constructor(camW: Vec3, thundersound: ThunderSound, land: Land_Precomputation, cellSize: number = 0.1, numiters: number = 1024)
    {
        this.mThunder = thundersound;
        this.mLand = land;
        this.landRowLength = Math.floor(Math.sqrt(land.landTextureArray.length));
        this.mData = new Float32Array(numiters);


        const padding: number = 8;
        
        // determine dimx and dim y
        const dims = this.define_2D_slice(camW, this.mThunder.boundsMin, this.mThunder.boundsMax, cellSize, padding);

       const w = Math.max(1, Math.round(this.boltWidthWorld / cellSize));
        const sourceDims: Vec3 = vec3.create(w, w, 0.0);
        
        this.fdtd = new FDTD_2D(dims[0], dims[1], sourceDims, cellSize, 0.00204, numiters, padding);

        console.log("dims", dims[0], dims[1]);

        this.mAudioHandler = new AudioHandler(this.fdtd.dtime);

        console.log("recording for: ", this.fdtd.dtime * numiters, " seconds");


        this.set_solid(dims, padding); // also writes into fdtd

        // project world positions of lightning onto 2d grid
        const thunderpos_projected = this.world2grid_arr(this.mThunder.worldPositions);

        // for debugging
        const m = this.world2grid(camW);
        const bboxmin = this.world2grid(this.mThunder.boundsMin);
        const bboxmax = this.world2grid(this.mThunder.boundsMax);

        console.log("micpos in grid", m[0], m[1]);
        console.log("bboxmin in grid", bboxmin[0], bboxmin[1]);
        console.log("bboxmax in grid", bboxmax[0], bboxmax[1]);

        this.fdtd.set_mic_at(m[0] + FLT_ERR, m[1] + FLT_ERR);

        console.log(this.mThunder.times); // check to see that elements are sorted but no biggie if not, we may want to make an atomic counter in the gpu side at some point bc it currently checks the whole sound buffer


        this.fdtd.inject_sound_at(thunderpos_projected, this.mThunder.pointPressures, this.mThunder.times);

        // TODO: determine dynamic number of iterations based on how far thunder is and speed of sound
        // const dist = vec3.dist(camW, thunder);
        // const secondsToListen = Math.ceil(FDTD.c * dist);
        // numiters = Math.max(numiters, Math.ceil(secondsToListen / this.fdtd.dtime * 1.5)); // give it a bit to dissipate

    }

    // height of the terrain at world position (wx, wz), or -Infinity outside the height map
    private terrain_height(wx: number, wz: number): number {
        const halfRow = Math.floor(this.landRowLength * 0.5);

        const landX = Math.floor(wx / this.landCellSize) + halfRow;
        const landZ = Math.floor(wz / this.landCellSize) + halfRow;

        if (landX < 0 || landX >= this.landRowLength || landZ < 0 || landZ >= this.landRowLength) { return -Infinity; }
        return this.mLand.landTextureArray[landZ * this.landRowLength + landX] * Land_Precomputation.heightScale * SIM_TO_METERS;    
    }

    // Takes the cross section defined by define_2D_slice, makes a buffer for solids, then calls populate_solid_buffer in FDTD_2D.ts
    private set_solid(dims: Vec2, padding: number): void {

        // grid -> world is the inverse of world2gridmat. A world position is linear in the cell index, so get the world
        // position of the center of cell (0, 0) and the world step per cell in x and y once, then walk the grid with plain arithmetic.
        const grid2worldmat = mat3.inverse(this.world2gridmat);
        const firstCell = vec3.add(this.gridoriginworld, vec3.transformMat3(vec3.create(0.5, 0.5, 0.0), grid2worldmat));
        const stepX = vec3.transformMat3(vec3.create(1.0, 0.0, 0.0), grid2worldmat);  // world step for +1 cell in x
        const stepY = vec3.transformMat3(vec3.create(0.0, 1.0, 0.0), grid2worldmat);  // world step for +1 cell in y

        // fill solids
        var mask = new Float32Array(dims[0] * dims[1]);

        var oneCounter = 0;
        for(var y = 0; y < dims[1]; y++) {
            for(var x = 0; x < dims[0]; x++) {
                const currIndex = y * dims[0] + x;

                // set padding rows and cols to 0
                if(y < padding || dims[1] - y <= padding ||
                x < padding || dims[0] - x <= padding ) {
                    mask[currIndex] = 0.0;
                }
                else {
                    // world position of the center of this cell
                    const wx = firstCell[0] + x * stepX[0] + y * stepY[0];
                    const wy = firstCell[1] + x * stepX[1] + y * stepY[1];
                    const wz = firstCell[2] + x * stepX[2] + y * stepY[2];

                    // solid if this cell is at or below the terrain surface
                    if (this.terrain_height(wx, wz) >= wy) {
                        mask[currIndex] = 1.0;
                        oneCounter++
                    }
                    else {
                        mask[currIndex] = 0.0;
                    }
                }
            }
        }
        console.log("solid cells:", oneCounter, "/", mask.length);

        // populate on fdtd_2d side
        const Y = FDTD.admittanceFromR(this.mLand.reflection);
        this.fdtd.populate_solid_buffer(mask, Y);
    }

    private define_2D_slice(micPos3D: Vec3, bboxMin3D: Vec3, bboxMax3D: Vec3,  cellWidth: number, padding: number): Vec2 {

        // Find horizontal distance given bounding box data
        const midpoint = vec3.midpoint(bboxMin3D, bboxMax3D);
        const mic_to_mid = vec3.create(midpoint[0] - micPos3D[0], 0.0, midpoint[2] - micPos3D[2]);  // XZ only

        let hdir = vec3.normalize(mic_to_mid);
        if (vec3.length(mic_to_mid) < 1e-6) { hdir = vec3.create(1.0, 0.0, 0.0); }  // test the vector that was normalized
        const up = vec3.create(0.0, 1.0, 0.0);
        const side = vec3.cross(hdir, up);

        const s = 1.0 / cellWidth;

        this.world2gridmat = mat3.create(
            hdir[0] * s, up[0] * s, side[0] * s,
            hdir[1] * s, up[1] * s, side[1] * s,
            hdir[2] * s, up[2] * s, side[2] * s
        );

        // horizontal extent: signed distance along hdir from the mic to each of the four XZ corners of the bbox.
        // The mic itself is at t = 0, and a corner can be behind it (negative t).
        let tLo = 0.0;
        let tHi = 0.0;
        for (const cx of [bboxMin3D[0], bboxMax3D[0]]) {
            for (const cz of [bboxMin3D[2], bboxMax3D[2]]) {
                const t = (cx - micPos3D[0]) * hdir[0] + (cz - micPos3D[2]) * hdir[2];
                tLo = Math.min(tLo, t);
                tHi = Math.max(tHi, t);
            }
        }
        const extentXZ = tHi - tLo;

        const margin = padding * 2;
        const dimx = Math.ceil(extentXZ / cellWidth) + margin * 2; // mic and source will sit 16 cells from border if pml padding = 8

        // vertical: sample the terrain along the slice between the mic and the source to find how tall the slice must be
        let terrainMin = Infinity;
        let terrainMax = -Infinity;
        const samples = Math.max(2, Math.ceil(extentXZ / this.landCellSize));
        for (let i = 0; i <= samples; i++) {
            const t = tLo + (i / samples) * extentXZ;
            const h = this.terrain_height(micPos3D[0] + hdir[0] * t, micPos3D[2] + hdir[2] * t);
            if (h > -Infinity) {
                terrainMin = Math.min(terrainMin, h);
                terrainMax = Math.max(terrainMax, h);
            }
        }
        if (terrainMin === Infinity) {  // slice is outside the height map, so there is no terrain to fit
            terrainMin = Math.min(micPos3D[1], bboxMin3D[1]);
            terrainMax = terrainMin;
        }

        // world heights of the bottom and top of the grid, including the PML rows
        const yBottom = Math.min(terrainMin, micPos3D[1], bboxMin3D[1]) - this.groundDepth - padding * cellWidth;
        const yTop    = Math.max(terrainMax, micPos3D[1], bboxMax3D[1]) + this.headroom + padding * cellWidth;
        const dimy = Math.ceil((yTop - yBottom) / cellWidth);

        // world position of the bottom left corner of cell (0, 0)
        this.gridoriginworld = vec3.create(
            micPos3D[0] + hdir[0] * (tLo - margin * cellWidth),
            yBottom,
            micPos3D[2] + hdir[2] * (tLo - margin * cellWidth)
        );
        const dims = vec2.create(dimx, dimy);

        return dims;
    }

    private world2grid_arr(worldPosArr: Float32Array): Int32Array
    {
        assert(worldPosArr.length % 3 == 0, "input array in thunder sound solver 2d must be multiple of 3");
        const projected = new Int32Array(this.mThunder.pointCount * 2);
        // convert the positions from world to grid space
        for (let i = 0; i < this.mThunder.pointCount; i++)
        {
            const idx = i * 3;

            let worldpos = vec3.create(worldPosArr[idx], worldPosArr[idx+1], worldPosArr[idx+2]);
            const localxy = this.world2grid(worldpos);
            
            // write
            projected[i * 2] = localxy[0];
            projected[i * 2 + 1] = localxy[1];
        }
        return projected;
    }

    // worldpos to (cell x, cell y, offset)
    private world2grid(worldPos: Vec3): Vec3 {
        return vec3.transformMat3(vec3.subtract(worldPos, this.gridoriginworld), this.world2gridmat);
    }

async simulate(debug:boolean = true): Promise<void> {
        // call fdtd to simulate
    this.mData = await this.fdtd.start_simulation(debug);
    this.simulated = true;
   }

   // WARNING: ONLY CALL THESE AFTER SIMULATE FINISHES
   // downloads recording
   public download_recording(use_lowpass: boolean = true): void {
    if (!this.simulated) {
        console.log("HAVE NOT CALLED simulate(), WILL NOT DOWNLOAD");
        return;
    }
    console.log("downloading");
    if (use_lowpass)
        this.mAudioHandler.save_recording(this.mData, "sim", true, 44100, FDTD.c / (10 * this.fdtd.dspace));
    else
         this.mAudioHandler.save_recording(this.mData, "sim");
   }

    public get_recording(): AudioBuffer | undefined {
        if (!this.simulated) {
            console.log("have not called simulate(), no recording to get");
            return undefined;
        }
        const fs = audioContext.sampleRate;   // import from sound.ts
        const samples = this.mAudioHandler.process(
            this.mData!, fs, FDTD.c / (10 * this.fdtd.dspace), true
        ); // normalize so we can hear things

        return bufferFromSamples([samples], fs);
    }

}