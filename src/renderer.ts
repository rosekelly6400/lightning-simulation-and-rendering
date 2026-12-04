import { Camera } from './stage/camera';
import { Cloud_Precomputation } from './stage/cloud_precomputation';
import { Land_Precomputation } from './stage/land_precomputation';
import { LightGrid_Precomputation } from './stage/lightGrid_precomputation';
import { Stage } from './stage/stage';
import { assert } from './utils/util';
import { Pane } from 'tweakpane';

export var canvas: HTMLCanvasElement;
export var canvasFormat: GPUTextureFormat;
export var context: GPUCanvasContext;
export var device: GPUDevice;
// export var canvasTextureView: GPUTextureView;
let paneContainer: HTMLDivElement | undefined;
export function createPane(title: string, expanded = true): Pane {
    if (!paneContainer) {
        paneContainer = document.createElement('div');
        Object.assign(paneContainer.style, {
            position: 'fixed', top: '8px', right: '8px',
            display: 'flex', flexDirection: 'column', gap: '8px',
            width: '256px', zIndex: '10',
        }); 
        document.body.appendChild(paneContainer); 
    }
    return new Pane({title, expanded, container: paneContainer });
}

export const fovYDegrees = 45;
export async function initWebGPU() {
    if (navigator.gpu === undefined) {
        const h = document.querySelector('#title') as HTMLElement;
        h.innerText = 'WebGPU is not supported in this browser.';
        throw new Error("WebGPU not supported on this browser");
    }
    const adapter = await navigator.gpu.requestAdapter();
    if (adapter === null) {
        const h = document.querySelector('#title') as HTMLElement;
        h.innerText = 'No adapter is available for WebGPU.';
        throw new Error("No WebGPU adapter");
    }

    device = await adapter.requestDevice(

             {
        requiredLimits: { 
        maxComputeWorkgroupStorageSize: adapter.limits.maxComputeWorkgroupStorageSize,
            maxStorageBufferBindingSize: adapter.limits. maxStorageBufferBindingSize,
            maxBufferSize: adapter.limits.maxBufferSize,
            maxStorageBuffersPerShaderStage: adapter.limits.maxStorageBuffersPerShaderStage,
            maxComputeInvocationsPerWorkgroup: adapter.limits.maxComputeInvocationsPerWorkgroup
        },
    }
    );

     // change to false if we don't want to print out these numbers
    if (true) {
        const L = device.limits;
        console.log("storage binding size:", L.maxStorageBufferBindingSize / 2**20, "MiB");
        console.log("max buffer size:", L.maxBufferSize / 2**20, "MiB");
        console.log("storage buffers per stage:", L.maxStorageBuffersPerShaderStage);          // a count
        console.log("workgroup storage:", L.maxComputeWorkgroupStorageSize / 1024, "KiB");      // bytes
        console.log("max invocations per workgroup:", L.maxComputeInvocationsPerWorkgroup);
        console.log("max workgroup size xyz:", L.maxComputeWorkgroupSizeX, L.maxComputeWorkgroupSizeY, L.maxComputeWorkgroupSizeZ);
    } 

    canvas = document.querySelector<HTMLCanvasElement>('#webgpu-canvas');
    assert(canvas !== null);
    const devicePixelRatio = window.devicePixelRatio;

    const resize = () => {
        const dpr = window.devicePixelRatio;
        canvas.width = Math.max(1, Math.floor(canvas.clientWidth * dpr));
        canvas.height = Math.max(1, Math.floor(canvas.clientHeight * dpr));
    };
    resize(); 

    new ResizeObserver(resize).observe(canvas);

    context = canvas.getContext('webgpu') as GPUCanvasContext;
    canvasFormat = navigator.gpu.getPreferredCanvasFormat();
    context.configure({
        device: device,
        format: canvasFormat,
    });



    console.log("WebGPU init successsful");
}

export abstract class Renderer {
    protected camera: Camera;
    protected cloud_precomputation: Cloud_Precomputation;
    protected land: Land_Precomputation;
    protected lightGrid_precomputation: LightGrid_Precomputation;
    protected usesLightGrid = true;
    protected pane?: Pane;

    protected prevTime: number = 0;
    protected dt:  number = 0;
    private frameRequestId: number;

    constructor(stage: Stage) {
        this.camera = stage.camera;
        this.cloud_precomputation = stage.cloud_precomputation;
        this.land = stage.land;

        this.frameRequestId = requestAnimationFrame((t) => this.onFrame(t));
        this.land.calculateLandBuffer(0.0);
        this.lightGrid_precomputation = stage.lightGrid_precomputation;
        this.cloud_precomputation.onFrame(0.0, 0.7);
    }

    stop(): void {
        cancelAnimationFrame(this.frameRequestId);
        this.pane?.dispose();
    }

    protected abstract draw(): void;

    private onFrame(time: number) {
        if (this.prevTime == 0) {
            this.prevTime = time;
        }

        let deltaTime = time - this.prevTime;
        // added this for sound me thinks rebecca? 
        this.dt = deltaTime;
        this.camera.onFrame(deltaTime);
        
        

        this.draw();

        this.prevTime = time;
        this.frameRequestId = requestAnimationFrame((t) => this.onFrame(t));
    }
}



   