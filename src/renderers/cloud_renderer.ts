import * as renderer from '../renderer';
import * as shaders from '../shaders/shaders';
import { Stage } from '../stage/stage';
import type { SharedLightningBuffers } from '../lightning/lightning_generation';
import { LightningDrawing } from './lightning_renderer';
import { BoltGizmos } from './bolt_gizmos';
import { LightningBloom } from './lightning_bloom';
import {createPane} from '../renderer';


export class cloudRenderer extends renderer.Renderer {
    private stage: Stage;
    sceneUniformsBindGroupLayout: GPUBindGroupLayout;
    sceneUniformsBindGroup: GPUBindGroup;
    landSceneUniformsBindGroupLayout: GPUBindGroupLayout;
    landSceneUniformsBindGroup: GPUBindGroup;

    gbufferMatBindGroupLayout: GPUBindGroupLayout;
    gbufferMatBindGroup: GPUBindGroup;

    lightningPositionTexture: GPUTexture;
    lightningPositionTextureView: GPUTextureView;
    lightningPositionTextureSampler: GPUSampler;

    landPositionTexture: GPUTexture;
    landPositionTextureView: GPUTextureView;
    landPositionTextureSampler: GPUSampler;

    landColorTexture: GPUTexture;
    landColorTextureView: GPUTextureView;
    landColorTextureSampler: GPUSampler;

    landDepthTexture: GPUTexture;
    landDepthTextureView: GPUTextureView;

    lightningList: SharedLightningBuffers;
    lightningDrawing: LightningDrawing;

    params = { cloudDensity: 0.7 };

    pipeline: GPURenderPipeline;
    landPipeline: GPURenderPipeline;

    bloom: LightningBloom;
    bloomSettings = { strength: 2 };
    private editing: boolean;
    private waitingForBolts: boolean;
    private boltGizmos?: BoltGizmos;

    constructor(stage: Stage, onNavigate: () => void, { editing = false, waitForBolts = false } = {}) {
        super(stage);
        // needed to add this here so we can access the global time clock in stage
        this.stage = stage;
        this.editing = editing;
        this.waitingForBolts = waitForBolts;
        this.usesLightGrid = !editing;

        this.pane = createPane(editing ? 'Editing' : 'Animation');
        this.pane.addButton({ title: editing ? 'Animate' : 'Back to editing' }).on('click', () => {
            if (editing) {
                for (const bolt of stage.lightningBolts) {
                    try {
                        bolt.regenerate(bolt.params);
                    } catch (error) {
                        bolt.debugInfo.status = error instanceof Error ? error.message : 'Invalid lightning settings';
                        return;
                    }
                }
            }
            onNavigate();
        });
        this.pane.addInput(this.params, 'cloudDensity', {label: 'Cloud Density', min: 0, max: 1});
        this.pane.addButton({title: 'Regenerate Clouds'}).on('click', () => {
            this.cloud_precomputation.onFrame(this.prevTime, this.params.cloudDensity);
        });

        this.lightningDrawing = new LightningDrawing(stage, stage.lightningBolts[0]);
        this.bloom = new LightningBloom(renderer.device, renderer.canvasFormat, true);
        // ui for lightning
        const lightningControls = this.pane.addFolder({title: 'Lightning Bolt'});
        lightningControls.addInput(this.bloomSettings, 'strength', { label: 'Bloom strength', min: 0, max: 5, step: 0.1 });
        this.lightningDrawing.addControls(lightningControls, true, !editing);
        if (editing) {
            this.boltGizmos = new BoltGizmos(renderer.device, renderer.canvasFormat, renderer.canvas,
                this.camera, () => this.pane?.refresh(), bolt => {
                    if (stage.lightningBolts.includes(bolt)) this.lightningDrawing.regenerateBolt(bolt);
                });
        }

        // LIGHTNING TEXTURE SETUP
        this.lightningPositionTexture = renderer.device.createTexture({
            size: [renderer.canvas.width, renderer.canvas.height],
            format: renderer.canvasFormat,
            usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.RENDER_ATTACHMENT
        });
        this.lightningPositionTextureView = this.lightningPositionTexture.createView();
        this.lightningPositionTextureSampler = renderer.device.createSampler({
            addressModeU: "clamp-to-edge",
            addressModeV: "clamp-to-edge",
            magFilter: "linear",
            minFilter:"linear",
            mipmapFilter: "linear"
        });

        // LAND TEXTURE SETUP
        this.landPositionTexture = renderer.device.createTexture({
            size: [renderer.canvas.width, renderer.canvas.height],
            format: "rgba16float",
            usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.RENDER_ATTACHMENT
        });
        this.landPositionTextureView = this.landPositionTexture.createView();
        this.landPositionTextureSampler = renderer.device.createSampler({
            addressModeU: "clamp-to-edge",
            addressModeV: "clamp-to-edge",
            magFilter: "linear",
            minFilter:"linear",
            mipmapFilter: "linear"
        });

        this.landColorTexture = renderer.device.createTexture({
            size: [renderer.canvas.width, renderer.canvas.height],
            format: "rgba16float",
            usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.RENDER_ATTACHMENT
        });
        this.landColorTextureView = this.landColorTexture.createView();
        this.landColorTextureSampler = renderer.device.createSampler({
            addressModeU: "clamp-to-edge",
            addressModeV: "clamp-to-edge",
            magFilter: "linear",
            minFilter:"linear",
            mipmapFilter: "linear"
        });

        this.landDepthTexture = renderer.device.createTexture({
            size: [renderer.canvas.width, renderer.canvas.height],
            format: "depth24plus",
            usage: GPUTextureUsage.RENDER_ATTACHMENT
        });
        this.landDepthTextureView = this.landDepthTexture.createView();

        this.gbufferMatBindGroupLayout = renderer.device.createBindGroupLayout({
            label: "gbuffer material bind group layout",
            entries: [
                { // lightning position 
                    binding: 0,
                    visibility: GPUShaderStage.FRAGMENT,
                    texture: {}
                },
                { // lightning position sampler
                    binding: 1,
                    visibility: GPUShaderStage.FRAGMENT,
                    sampler: {}
                },
                { // land position 
                    binding: 2,
                    visibility: GPUShaderStage.FRAGMENT,
                    texture: {}
                },
                { // land position sampler
                    binding: 3,
                    visibility: GPUShaderStage.FRAGMENT,
                    sampler: {}
                },
                { // land color 
                    binding: 4,
                    visibility: GPUShaderStage.FRAGMENT,
                    texture: {}
                },
                { // land color sampler
                    binding: 5,
                    visibility: GPUShaderStage.FRAGMENT,
                    sampler: {}
                }
            ]
        });

        this.gbufferMatBindGroup = renderer.device.createBindGroup({
            label: "material bind group",
            layout: this.gbufferMatBindGroupLayout,
            entries: [
                {
                    binding: 0,
                    resource: this.lightningPositionTextureView
                },
                {
                    binding: 1,
                    resource: this.lightningPositionTextureSampler
                },
                {
                    binding: 2,
                    resource: this.landPositionTextureView
                },
                {
                    binding: 3,
                    resource: this.landPositionTextureSampler
                },
                {
                    binding: 4,
                    resource: this.landColorTextureView
                },
                {
                    binding: 5,
                    resource: this.landColorTextureSampler
                }
            ]
        });

        // SETUP FOR CLOUDS
        // 1) create the bind group layout
        this.sceneUniformsBindGroupLayout = renderer.device.createBindGroupLayout({
            label: "scene uniforms bind group layout",
            entries: [
                { // camera uniforms
                    binding: 0,
                    visibility: GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT,
                    buffer: { type: "uniform" }
                },
                { // cloud texture set
                    binding: 1,
                    visibility: GPUShaderStage.FRAGMENT,
                    buffer: { type: "read-only-storage" }
                },
                { // lighting texture set
                    binding: 2,
                    visibility: GPUShaderStage.FRAGMENT,
                    buffer: { type: "read-only-storage" }
                },
                { // lighting node array
                    binding: 3,
                    visibility: GPUShaderStage.FRAGMENT,
                    buffer: { type: "read-only-storage" }
                },
                { // reveal timing settings for each bolt
                    binding: 4,
                    visibility: GPUShaderStage.FRAGMENT,
                    buffer: { type: "read-only-storage" }
                },
                { // indices for each bolt
                    binding: 5,
                    visibility: GPUShaderStage.FRAGMENT,
                    buffer: { type: "read-only-storage" }
                },
                { // playback clock and shared disappearance settings
                    binding: 6,
                    visibility: GPUShaderStage.FRAGMENT,
                    buffer: { type: "uniform" }
                }
            ]
        });

        this.lightningList = stage.lightningSceneBuffers.getBuffers(stage.lightningBolts.length);
        this.sceneUniformsBindGroup = renderer.device.createBindGroup({
            label: "scene uniforms bind group",
            layout: this.sceneUniformsBindGroupLayout,
            entries: [
                {
                    binding: 0,
                    resource: { buffer: this.camera.uniformsBuffer }
                },
                {
                    binding: 1,
                    resource: { buffer: this.cloud_precomputation.cloudTextureStorageBuffer }
                },
                {
                    binding: 2,
                    resource: { buffer: this.lightGrid_precomputation.lightGridTextureStorageBuffer }
                },
                {
                    binding: 3,
                    resource: { buffer: this.lightningList.positions }
                },
                {
                    binding: 4,
                    resource: { buffer: this.lightningList.timing }
                },
                {
                    binding: 5,
                    resource: { buffer: this.lightningList.boltList }
                },
                {
                    binding: 6,
                    resource: { buffer: this.lightningList.playback }
                },
            ],
        });

        this.pipeline = renderer.device.createRenderPipeline({
            layout: renderer.device.createPipelineLayout({
                label: "cloud pipeline layout",
                bindGroupLayouts: [
                    this.sceneUniformsBindGroupLayout, this.gbufferMatBindGroupLayout
                ]
            }),
            vertex: {
                module: renderer.device.createShaderModule({
                    label: "vert shader",
                    code: shaders.volumetricVertWGSL
                }),
                entryPoint: 'main',
            },
            fragment: {
                module: renderer.device.createShaderModule({
                    label: "frag shader",
                    code: shaders.volumetricFragWGSL,
                }),
                entryPoint: 'main',
                constants: { editingPreview: Number(editing) },
                targets: [
                    {
                        format: renderer.canvasFormat,
                    },
                    { 
                        format: "rgba16float"  // visible bolt color to the bloom texture
                    },
                ]
            },
            primitive: {
                topology: 'triangle-list',
            },
        });

        // SETUP FOR LAND
        // 1) create the bind group layout
        this.landSceneUniformsBindGroupLayout = renderer.device.createBindGroupLayout({
            label: "land scene uniforms bind group layout",
            entries: [
                { // camera uniforms
                    binding: 0,
                    visibility: GPUShaderStage.VERTEX,
                    buffer: { type: "uniform" }
                },
                { // cloud texture set
                    binding: 1,
                    visibility: GPUShaderStage.VERTEX,
                    buffer: { type: "read-only-storage" }
                }
            ]
        });
        // 2) create the bind group (actually pass in buffer here)
        this.landSceneUniformsBindGroup = renderer.device.createBindGroup({
            label: "land scene uniforms bind group",
            layout: this.landSceneUniformsBindGroupLayout,
            entries: [
                {
                    binding: 0,
                    resource: { buffer: this.camera.uniformsBuffer }
                },
                {
                    binding: 1,
                    resource: { buffer: this.land.landTextureStorageBuffer }
                }
            ]
        });
        // 3) create the pipeline. We may need multiple pipeliens like a compute shader one
        this.landPipeline = renderer.device.createRenderPipeline({
            layout: renderer.device.createPipelineLayout({
                label: "all pipeline layout",
                bindGroupLayouts: [
                    this.landSceneUniformsBindGroupLayout
                ]
            }),
            depthStencil: {
                depthWriteEnabled: true,
                depthCompare: "less",
                format: "depth24plus"
            },
            vertex: {
                module: renderer.device.createShaderModule({
                    label: "vert shader",
                    code: shaders.landVertWGSL
                }),
                entryPoint: 'main',
            },
            fragment: {
                module: renderer.device.createShaderModule({
                    label: "frag shader",
                    code: shaders.landFragWGSL,
                }),
                entryPoint: 'main',
                targets: [
                    {
                        format: "rgba16float",
                    },
                    {
                        format: "rgba16float",
                    }
                ]
            },
            primitive: {
                topology: 'triangle-list',
            },
        });
    }

    // draw is called in renderer.ts, is overriden depending on which renderer is toggled
    override draw() {

        const encoderLightning = renderer.device.createCommandEncoder();

        // Lightning Pass
        const renderPassDescriptorLightning: GPURenderPassDescriptor = {
            colorAttachments: [
                {
                view: this.lightningPositionTextureView,
                clearValue: { r: 0.0, g: 0.0, b: 1.0, a: 0.0 },
                loadOp: 'clear',
                storeOp: 'store',
                },
            ],
        };

        //adding in timing
        if (this.waitingForBolts && this.stage.lightningBolts.every(bolt =>
            bolt.revealReady || bolt.debugInfo.status === 'Generation readback failed')) {
            this.waitingForBolts = false;
        }
        // Generate and read back pending bolts before the playback timeline begins.
        const playbackTime = this.waitingForBolts ? -1 : this.stage.lightningPlaybackTime;
        let buffers = this.lightningList;
        if (this.editing) {
            const duration = this.stage.lightningTiming.revealDuration;
            for (const bolt of this.stage.lightningBolts) {
                bolt.compute(encoderLightning);
                bolt.updateReveal(this.dt, duration, duration);
            }
        } else {
            buffers = this.stage.lightningSceneBuffers.update(encoderLightning, this.stage.lightningBolts, this.dt, playbackTime, this.stage.lightningTiming);
        }
        // if we add more bolts, the buffer sizes change so we need to reallocate.
        if (this.lightningList !== buffers) {
            this.lightningList = buffers;
            this.sceneUniformsBindGroup = renderer.device.createBindGroup({
            label: "scene uniforms bind group",
            layout: this.sceneUniformsBindGroupLayout,
            entries: [
                {
                    binding: 0,
                    resource: { buffer: this.camera.uniformsBuffer }
                },
                {
                    binding: 1,
                    resource: { buffer: this.cloud_precomputation.cloudTextureStorageBuffer }
                },
                {
                    binding: 2,
                    resource: { buffer: this.lightGrid_precomputation.lightGridTextureStorageBuffer }
                },
                {
                    binding: 3,
                    resource: { buffer: this.lightningList.positions }
                },
                {
                    binding: 4,
                    resource: { buffer: this.lightningList.timing }
                },
                {
                    binding: 5,
                    resource: { buffer: this.lightningList.boltList }
                },
                {
                    binding: 6,
                    resource: { buffer: this.lightningList.playback }
                },
            ],
        });
        }
        const renderPassLightning  = encoderLightning.beginRenderPass(renderPassDescriptorLightning);
        //I need to pass in the timing here
        this.lightningDrawing.render(renderPassLightning, this.editing ? undefined : playbackTime);

        renderPassLightning.end();

        renderer.device.queue.submit([encoderLightning.finish()]); // tell it to render on screen
        //again over all active bolts
        for (const bolt of this.stage.lightningBolts)
            bolt.afterSubmit();

        if (this.usesLightGrid) this.lightGrid_precomputation.onFrame(0.0, this.lightningList);

        // Land Pass
        const landEncoder = renderer.device.createCommandEncoder();
        const landCanvasTextureView = renderer.context.getCurrentTexture().createView();

        const landRenderPassDescriptor: GPURenderPassDescriptor = {
            colorAttachments: [
                {
                    view: this.landPositionTextureView,
                    clearValue: { r: 0.0, g: 0.0, b: 1.0, a: 0.0 },
                    loadOp: 'clear',
                    storeOp: 'store',
                },
                {
                    view: this.landColorTexture,
                    clearValue: { r: 0.0, g: 0.0, b: 0.0, a: 0.0 },
                    loadOp: 'clear',
                    storeOp: 'store',
                },
            ],
            depthStencilAttachment: {
                view: this.landDepthTextureView,
                depthClearValue: 1.0,
                depthLoadOp: "clear",
                depthStoreOp: "store"
            }
        };
        const landRenderPass  = landEncoder.beginRenderPass(landRenderPassDescriptor);

        landRenderPass.setPipeline(this.landPipeline); // we have only one render pipelin but there may be more pipelines u wanna put in
        landRenderPass.setBindGroup(shaders.constants.bindGroup_uniforms, this.landSceneUniformsBindGroup); // set ur own bind groups

        landRenderPass.draw(48000, 1, 0, 0); // num vertices of the triangle, other data. Will change depending on the data u pass in

        landRenderPass.end();

        renderer.device.queue.submit([landEncoder.finish()]); // tell it to render on screen
        
        // Combine pass (including clouds)
        const encoder = renderer.device.createCommandEncoder();
        const canvasTextureView = renderer.context.getCurrentTexture().createView();
        // another canvas sized texture containing only visible light from the bolts. we will blur and then add it to our original canvas 
        const bloomTarget = this.bloom.getBoltTarget(renderer.canvas.width, renderer.canvas.height);


        const renderPassDescriptor: GPURenderPassDescriptor = {
            colorAttachments: [
                {
                view: canvasTextureView,
                clearValue: { r: 0.0, g: 0.0, b: 0.3, a: 1.0 },
                loadOp: 'clear',
                storeOp: 'store',
                },
                { 
                    view: bloomTarget, 
                    loadOp: 'clear', 
                    storeOp: 'store' 
                },
            ],
        };

        const renderPass  = encoder.beginRenderPass(renderPassDescriptor);

        renderPass.setPipeline(this.pipeline); 
        renderPass.setBindGroup(shaders.constants.bindGroup_uniforms, this.sceneUniformsBindGroup); // set ur own bind groups
        renderPass.setBindGroup(1, this.gbufferMatBindGroup);

        renderPass.draw(3, 1, 0, 0); // num vertices of the triangle, other data. Will change depending on the data u pass in

        renderPass.end();
        // we bloom after the cloud pass and add it back to our original img
        this.bloom.render(encoder, canvasTextureView, this.bloomSettings.strength);
        this.boltGizmos?.draw(encoder, canvasTextureView, this.lightningDrawing.selectedBolt);

        renderer.device.queue.submit([encoder.finish()]); // tell it to render on screen
        if (!this.editing && !this.waitingForBolts) {
            this.stage.lightningPlaybackTime += Math.max(0, this.dt) / 1000; //time update
        }
    }

    override stop() {
        super.stop();
        this.boltGizmos?.destroy();
        this.bloom.destroy();
    }
}
