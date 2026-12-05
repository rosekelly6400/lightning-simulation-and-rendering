import {Mat3Arg, mat3, vec3, Vec3} from "wgpu-matrix";
import { assert } from "../utils/util";
import { SIM_TO_METERS } from '../sound/units';

 // THUNDER SOUND UNIT IS IN METERS
export class ThunderSound {
    private n; // number of points in the positions, pressures, time buffer
    private positions: Float32Array; // size 3 * n, unit: meters. array of 3d positions world space
    private pressures: Float32Array;  // size n. how loud the lightning should sound
    private time: Float32Array; //size n, unit: seconds. time at which said point goes off 

    private bboxmin: Vec3; // bbox min of lightning in world coords
    private bboxmax: Vec3; // bbox max


    constructor(worldpos_arr:Float32Array, pressures_arr: Float32Array) {

       assert(worldpos_arr.length% 3 == 0, "thundersound world positions input does not divide by 3");

        this.n = Math.floor(worldpos_arr.length / 3);

        // list of the positions in 3d space, so like [0, 0,0, , .2, .1, .8, ,4., 1.2, 9.] this has 3 nodes for the bolt
        this.positions = worldpos_arr;
        this.pressures = pressures_arr;
        this.time = new Float32Array(this.n);

        this.bboxmin = vec3.create(worldpos_arr[0], worldpos_arr[1], worldpos_arr[2]);
        this.bboxmax = vec3.create(worldpos_arr[0], worldpos_arr[1], worldpos_arr[2]);

        for (let offset = 3; offset < worldpos_arr.length; offset += 3) {
            for (let axis = 0; axis < 3; axis++) {
                const coordinate = worldpos_arr[offset + axis];
                this.bboxmin[axis] = Math.min(this.bboxmin[axis], coordinate);
                this.bboxmax[axis] = Math.max(this.bboxmax[axis], coordinate);
            }
        }
    }

    static fromPointBuffer(data: ArrayBuffer, byteOffset: number, unitsToMeters: number = SIM_TO_METERS): ThunderSound {
        // the GPU export stores a count, padding, then one vec4 per main channel point
        const pointCount = new Uint32Array(data, byteOffset, 1)[0];
        const gpuPoints = new Float32Array(data, byteOffset + 16, pointCount * 4);
        const worldPositions = new Float32Array(pointCount * 3);

        for (let point = 0; point < pointCount; point++) {
            const source = point * 4;
            const destination = point * 3;
            worldPositions[destination] = gpuPoints[source] * unitsToMeters;
            worldPositions[destination+1] = gpuPoints[source+1] * unitsToMeters;
            worldPositions[destination+2] = gpuPoints[source+2] * unitsToMeters;
        }

        const pressures = new Float32Array(pointCount).fill(-60000); // in pascals
        const thunder = new ThunderSound(worldPositions, pressures);

        return thunder;
    }

    // READ REBECCA HEREE!!! times are SCENE SECONDS where each point emits when it is revealed
    // for ur solver running one bolt at a time, subtract the bolt's start time and convert the resulting seconds to solver steps before injecting sound
    
    // updateTimes(appearAt: number, revealDuration: number, maximumDepth: number) 
    //sorry i dont use this ever
    updateTimes(revealDuration: number, maximumDepth: number) {
        const secondsPerDepth = maximumDepth > 0 ? Math.max(0, revealDuration) / maximumDepth : 0;
        for (let point = 0; point < this.time.length; point++) {
            this.time[point] = point * secondsPerDepth;
        }
    }

    get pointCount() { 
        return this.n; 
    }
    get worldPositions() { 
        return this.positions; 
    }
    get pointPressures() { 
        return this.pressures; 
    }
    get boundsMin() { 
        return this.bboxmin; 
    }
    get boundsMax() { 
        return this.bboxmax; 
    }
    get times() {
        return this.time;
    }

}
