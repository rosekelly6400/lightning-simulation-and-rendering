import * as renderer from '../renderer';
import { Stage } from '../stage/stage';
import { ThunderSoundSolver2D } from '../sound/thunder_sound_solver_2d';
import { ThunderSound } from '../sound/thunder_sound';
import sounddebug from '../shaders/sound/sound_debug_visualizer.wgsl';
import { play } from '../sound/sound';
import { SIM_TO_METERS } from '../sound/units';
import { vec3 } from 'wgpu-matrix';

export class sound2Renderer extends renderer.Renderer {

    pipeline: GPURenderPipeline;
    sceneUniformsBindGroupLayout: GPUBindGroupLayout;
    sceneUniformsBindGroup: GPUBindGroup;
    vertexBuffer: GPUBuffer;

    dev_pressureBuffer: GPUBuffer;

    solver: ThunderSoundSolver2D;


    constructor(stage: Stage) {
        super(stage);

        // 1. set up dx - the voxel spacing, and specify numiters (how many pieces of recording data)
        const dx =  0.3; // in meters
        const numiters = 10000;

        // EXPERIMENT: dummy positions, pressures, times
        const n = 119;


        const  boltPoints = new Float32Array([0,5,0,0.00920875184237957,4.900939464569092,-0.01011075358837843,0.02048000693321228,4.802542209625244,-0.023929812014102936,0.02737118862569332,4.703960418701172,-0.039229974150657654,0.024009808897972107,4.6056623458862305,-0.05729037523269653,0.0429350845515728,4.51042366027832,-0.08119465410709381,0.04879739508032799,4.410877704620361,-0.08869116008281708,0.06093161180615425,4.311634063720703,-0.08683772385120392,0.07291360199451447,4.214338779449463,-0.06708774715662003,0.08888693898916245,4.117020606994629,-0.05053406208753586,0.11978864669799805,4.023179531097412,-0.03507741913199425,0.16711515188217163,3.9350979328155518,-0.03643493354320526,0.10648016631603241,3.8600566387176514,-0.06274476647377014,0.06651943922042847,3.7683908939361572,-0.06201643496751785,0.015207815915346146,3.6826117038726807,-0.05900891125202179,-0.04169290140271187,3.600937843322754,-0.06858532130718231,-0.09017884731292725,3.5215811729431152,-0.10534961521625519,-0.12515534460544586,3.445350408554077,-0.15980616211891174,-0.15928688645362854,3.3675601482391357,-0.2125670164823532,-0.18787787854671478,3.28729248046875,-0.26490873098373413,-0.22304017841815948,3.2051565647125244,-0.30982309579849243,-0.2513542175292969,3.117418050765991,-0.3485564589500427,-0.2802661657333374,3.032508611679077,-0.39276593923568726,-0.30430111289024353,2.9429776668548584,-0.43026986718177795,-0.3213152289390564,2.8487167358398438,-0.4589993357658386,-0.3596852123737335,2.7572824954986572,-0.4719432592391968,-0.39185288548469543,2.662865161895752,-0.479057252407074,-0.4068126976490021,2.5640931129455566,-0.48356127738952637,-0.4386209547519684,2.4718329906463623,-0.4617370069026947,-0.465443879365921,2.376002550125122,-0.45188620686531067,-0.49862098693847656,2.282756805419922,-0.4375852346420288,-0.5515740513801575,2.199089527130127,-0.4235944151878357,-0.6101465821266174,2.1186411380767822,-0.4137290120124817,-0.6643229722976685,2.0373826026916504,-0.43522241711616516,-0.7084896564483643,1.9541552066802979,-0.4687262773513794,-0.7432767152786255,1.8722612857818604,-0.5143688321113586,-0.7627643346786499,1.7908706665039062,-0.5691026449203491,-0.7584875226020813,1.7095285654067993,-0.6271127462387085,-0.7804782390594482,1.62516188621521,-0.6760889291763306,-0.8186855912208557,1.5398005247116089,-0.7114956378936768,-0.862048864364624,1.4543125629425049,-0.7399812936782837,-0.902000904083252,1.3673893213272095,-0.7691047191619873,-0.9539788365364075,1.2827402353286743,-0.7806298136711121,-0.9992823004722595,1.1962991952896118,-0.8024367094039917,-1.034790277481079,1.1090012788772583,-0.8358770608901978,-1.0693751573562622,1.0220307111740112,-0.8710905909538269,-1.1070564985275269,0.9344825148582458,-0.9013465642929077,-1.141210675239563,0.8438878655433655,-0.9263685345649719,-1.1891156435012817,0.7563670873641968,-0.9330931901931763,-1.2303107976913452,0.6674277186393738,-0.9132753014564514,-1.2501723766326904,0.5919694900512695,-0.8507327437400818,-1.2637298107147217,0.5093904733657837,-0.7959887981414795,-1.260890007019043,0.42254045605659485,-0.7465013265609741,-1.2454562187194824,0.3343234956264496,-0.7020090222358704,-1.2369532585144043,0.24869975447654724,-0.6510553359985352,-1.2305750846862793,0.1674555242061615,-0.5931010842323303,-1.2100858688354492,0.0900845155119896,-0.5331517457962036,-1.1783273220062256,0.02024991065263748,-0.4690071940422058,-1.1769810914993286,-0.053135767579078674,-0.4010901153087616,-1.1983680725097656,-0.13025468587875366,-0.3411295711994171,-1.117302656173706,-0.18712405860424042,-0.32719120383262634,-1.0489431619644165,-0.25991010665893555,-0.3217909336090088,-0.992251455783844,-0.3366915285587311,-0.3516349792480469,-0.9489070177078247,-0.4210507869720459,-0.3833332061767578,-0.9039438366889954,-0.5103570222854614,-0.3849789500236511,-0.8333319425582886,-0.5751587152481079,-0.35643601417541504,-0.7749002575874329,-0.648709237575531,-0.3221423029899597,-0.7055150270462036,-0.7206757664680481,-0.32469290494918823,-0.647004246711731,-0.7956584692001343,-0.2938046455383301,-0.584291934967041,-0.8728073835372925,-0.2830711603164673,-0.5289260745048523,-0.9560599327087402,-0.281164288520813,-0.47015681862831116,-1.036797046661377,-0.2864263653755188,-0.4535824656486511,-1.129866600036621,-0.2538171708583832,-0.4198395013809204,-1.220227599143982,-0.22742947936058044,-0.39416781067848206,-1.3134530782699585,-0.20193469524383545,-0.38771340250968933,-1.394803524017334,-0.14413809776306152,-0.4114077091217041,-1.473973035812378,-0.08782848715782166,-0.4071652293205261,-1.546997308731079,-0.019641585648059845,-0.44218578934669495,-1.6289232969284058,0.025764204561710358,-0.4903956353664398,-1.7163242101669312,0.0318380631506443,-0.5437665581703186,-1.7998100519180298,0.018359720706939697,-0.5952656269073486,-1.8847452402114868,0.02992922067642212,-0.6451299786567688,-1.970679521560669,0.018578723073005676,-0.6754379272460938,-2.0557658672332764,0.06149434670805931,-0.7068213820457458,-2.1451992988586426,0.09338070452213287,-0.7363061904907227,-2.232583522796631,0.13204121589660645,-0.778035581111908,-2.3229739665985107,0.12264955788850784,-0.8118405938148499,-2.4169929027557373,0.12685392796993256,-0.8068985342979431,-2.516629934310913,0.1337839961051941,-0.8050069808959961,-2.615776300430298,0.14668400585651398,-0.7967789173126221,-2.71543288230896,0.14760513603687286,-0.785739541053772,-2.814790964126587,0.14513076841831207,-0.7694346904754639,-2.913245439529419,0.13873830437660217,-0.7583928108215332,-3.012632369995117,0.13930581510066986,-0.7586300373077393,-3.112604856491089,0.14164406061172485,-0.7700368762016296,-3.211369276046753,0.15238991379737854,-0.7901061177253723,-3.307953119277954,0.16878445446491241,-0.8027264475822449,-3.4001100063323975,0.20549710094928741,-0.7833098769187927,-3.4950449466705322,0.18079137802124023,-0.7748941779136658,-3.566892623901367,0.11174719780683517,-0.7153171300888062,-3.6314399242401123,0.15954071283340454,-0.6789765954017639,-3.7244784832000732,0.16435615718364716,-0.6257911324501038,-3.8079617023468018,0.17856340110301971,-0.5687261819839478,-3.8817265033721924,0.2146514654159546,-0.5005708932876587,-3.94718599319458,0.2473611682653427,-0.4121703505516052,-3.9910221099853516,0.2311210334300995,-0.32425546646118164,-4.033002853393555,0.20856918394565582,-0.2597096562385559,-4.103925704956055,0.23691996932029724,-0.21268445253372192,-4.183687686920166,0.19914868474006653,-0.2058677077293396,-4.282797813415527,0.18771551549434662,-0.16497080028057098,-4.374000072479248,0.18462279438972473,-0.12262482941150665,-4.463054180145264,0.20124271512031555,-0.08344657719135284,-4.551597595214844,0.22624608874320984,-0.07593979686498642,-4.59429407119751,0.1361314207315445,-0.004113137722015381,-4.646249771118164,0.08985467255115509,-0.06158948689699173,-4.727772235870361,0.09696611762046814,-0.049778107553720474,-4.77520227432251,0.009725704789161682,-0.09047051519155502,-4.862271308898926,0.03735044598579407,0.0019198954105377197,-4.884639739990234,0.006307551637291908]); // points in simulation space

        const boltPointsMeters = boltPoints.map(v => v * SIM_TO_METERS); // Float32Array.map keeps the type
       
        const pres = new Float32Array(n).fill(-60000); // each channel of thunder is ~6000 pa, also expansion of space so neg pressure
        
        // 2. set up thundersound object

        const ts = new ThunderSound(boltPointsMeters, pres); // everythingin metric system

        // 3. set up solver
        const camera_pos_meters = vec3.mulScalar(this.camera.cameraPos, SIM_TO_METERS);

        this.solver = new ThunderSoundSolver2D(camera_pos_meters, ts, this.land, dx, numiters);

        // 4. menu items
        this.pane = renderer.createPane('Sound Renderer');
        // add more as necessary

        this.pane.addButton({title: 'simulate'}).on('click', () => this.simulate(true));

        // 5. IGNORE BELOW; NOT RELEVANT FOR ACTUAL SOUND SIMULATION: debug visualization for sound simulation. referenced code from https://github.com/GoogleChromeLabs/your-first-webgpu-app-codelab/blob/main/03-grid-of-squares.html
        const vertices = new Float32Array([
            -1, -1,
            1, -1,
            1,  1,

            -1, -1,
            1,  1,
            -1,  1,
        ]);

        this.vertexBuffer = renderer.device.createBuffer({
            label: "Cell vertices",
            size: vertices.byteLength,
            usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST,
        });

        renderer.device.queue.writeBuffer(this.vertexBuffer, 0, vertices);


        // Create a buffer that describes the grid.
        const uniformArray = new Float32Array([this.solver.fdtd.dims[0], this.solver.fdtd.dims[1], this.solver.fdtd.camposgrid[0], this.solver.fdtd.camposgrid[1]]);

        const uniformBuffer = renderer.device.createBuffer({
            label: "Grid Uniforms",
            size: uniformArray.byteLength,
            usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
        });
        renderer.device.queue.writeBuffer(uniformBuffer, 0, uniformArray);

        // it might be good how to figure out how to use indirect buffers to put this for visualization or else we can copy over the pressure buffer from cpu then back to gpu
        this.dev_pressureBuffer = renderer.device.createBuffer({
            label: "pressure buffer",
            size:  this.solver.fdtd.pressurebuffer.byteLength,
            usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST | GPUBufferUsage.COPY_SRC
        }); // we need to upate this

        const dev_solids = renderer.device.createBuffer({
            label: "solid buffer",
            size:  this.solver.fdtd.solidbuffer.byteLength,
            usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST | GPUBufferUsage.COPY_SRC
        });
        renderer.device.queue.writeBuffer(dev_solids, 0,  this.solver.fdtd.solidbuffer);


        this.sceneUniformsBindGroupLayout = renderer.device.createBindGroupLayout({
            label: "cell renderer bind group layout",
            entries: [
                { binding: 0, visibility: GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT, buffer: { type: "uniform" } },
                { binding: 1, visibility: GPUShaderStage.FRAGMENT, buffer: { type: "read-only-storage" } },  // pressure
                { binding: 2, visibility: GPUShaderStage.FRAGMENT, buffer: { type: "read-only-storage" } },  // solids
            ]
        });

        // Create a bind group to pass the grid uniforms into the pipeline
        this.sceneUniformsBindGroup = renderer.device.createBindGroup({
            label: "Cell renderer bind group",
            layout: this.sceneUniformsBindGroupLayout,
            entries: [
                {   
                    binding: 0,
                    resource: { buffer: uniformBuffer } 
                },
                 {   
                    binding: 1,
                    resource: { buffer: this.dev_pressureBuffer} 
                },
                 {   
                    binding: 2,
                    resource: { buffer: dev_solids } 
                }
        ],
        });

        const vertexBufferLayout: GPUVertexBufferLayout = {
            arrayStride: 8,
            attributes: [{
            format: "float32x2",
            offset: 0,
            shaderLocation: 0, // Position. Matches @location(0) in the @vertex shader.
            }],
        };

        const cellShaderModule = renderer.device.createShaderModule({
            label: "Cell shader",
            code: sounddebug,
        });

        this.pipeline = renderer.device.createRenderPipeline({
            label: "Cell pipeline",
            layout: renderer.device.createPipelineLayout({
                bindGroupLayouts: [this.sceneUniformsBindGroupLayout]
            }),
            vertex: { module: cellShaderModule, entryPoint: "vertexMain", buffers: [vertexBufferLayout] },
            fragment: { module: cellShaderModule, entryPoint: "fragmentMain", targets: [{ format: renderer.canvasFormat }] }
        });

    }

    // LOOK: USE THIS AS A SAMPLE FOR WHATEVER YOU NEED
    private async simulate(debug: boolean=false): Promise<void> {
        // if debug is turned on, then we can see the visual debugger
        await this.solver.simulate(debug); // simualte, write to internal mData
        this.solver.download_recording(true); // download recording now stored inside solver

        const recording: AudioBuffer = this.solver.get_recording();

        play(recording);
    }


    override stop() {
        super.stop();
    }

      // TODO: check https://pubs.aip.org/aip/jpr/article/54/4/043101/3373738/Speed-of-sound-in-humid-air-Accurate-thermodynamic for speed of sound with humidity, delays are ~ 0.01 seconds on oom

    // IGNORE BELOW; THIS IS ONLY FOR THE DEBUG VIEW, IRRELEVANT TO ACUTALLY SIMULATE
    override draw() {

         // Upload the updated data to the GPU buffer
            renderer.device.queue.writeBuffer(
                this.dev_pressureBuffer,
                0,
                this.solver.fdtd.pressurebuffer  
            );

            const encoder = renderer.device.createCommandEncoder();
            const canvasTextureView = renderer.context.getCurrentTexture().createView();
    
            const renderPassDescriptor: GPURenderPassDescriptor = {
                colorAttachments: [
                    {
                    view: canvasTextureView,
                    clearValue: { r: 0.0, g: 0.0, b: 1.0, a: 1.0 },
                    loadOp: 'clear',
                    storeOp: 'store',
                    },
                ],
            };
    
            const renderPass = encoder.beginRenderPass(renderPassDescriptor);
    
            renderPass.setPipeline(this.pipeline); 
            renderPass.setBindGroup(0, this.sceneUniformsBindGroup); // set ur own bind groups
            renderPass.setVertexBuffer(0, this.vertexBuffer);

    
            renderPass.draw(6, this.solver.fdtd.dims[0] * this.solver.fdtd.dims[1]);
    
            renderPass.end();
    
            renderer.device.queue.submit([encoder.finish()]); // tell it to render on screen
        }
}
