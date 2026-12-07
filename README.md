# Lightning Simulation and Rendering
#### Dec 2026

[Link to Live Demo](https://rosekelly6400.github.io/lightning-simulation-and-rendering/)

TODO: put a gif or video the application

## Authors:
- Rebecca Feng | [LinkedIn](https://www.linkedin.com/in/beckyfeng0803/) | [Website](https://beckyfeng08.github.io) | [Github](https://github.com/beckyfeng08)
- Rose Kelly | [LinkedIn](https://www.linkedin.com/in/rose-kelly-b480b01a8/) | [Github](https://github.com/rosekelly6400)
- Thomas Lee | LinkedIn | Website | Github

### Tested on
- Google Chrome Version 155.0.8059.80 (Official Build) (arm64) on Apple M4 Max
## Contents
1. [Overview](#1-overview)
2. [How to Build and Run](#2-how-to-build-and-run)
   - 2.1 [Requirements](#21-requirements)
   - 2.2 [How to run](#22-how-to-run)
   - 2.3 [How to use](#23-how-to-use)
3. [Implementation details](#2-implementation-details)
   - 3.1 [Lightning](#21-lightning)
   - 3.2 [Clouds](#22-clouds)
   - 3.3 [Sound](#23-sound)
   - 3.4 [Other](#24-other)
4. [Performance details](#3-performance-details)
   - 4.1 [Lightning](#31-lightning)
   - 4.2 [Clouds](#32-clouds)
   - 4.3 [Sound](#33-sound)
5. [References](#4-references)

## 1. Overview
TODO: put a description of our project here.

## 2. How to build and run

### 2.1 Requirements
This application is tested on the following GPU device limits. We expect your computer's GPU to have similar, if not better limits, to run this web app properly:
| Limit                          | default WebGPU | Minimum required
|--------------------------------|--------------|--------|
| Storage binding size           | 128 MiB      | 2048 MiB |
| Max buffer size                | 256 MiB     | 2048 MiB |
| Max storage buffers per stage  | 8        | 10 |
| Workgroup storage              | 16 KiB      | 32 KiB|
| Max invocations per workgroup  | 256      |  1024 |
| Max workgroup size (x y z)     | 256 256 64 |  256 256 64 |

You can check whether or not your computer's GPU meet these requirements by running the application, opening up the console, and reading off these values:
![specs](/images/README/specs.png)


### 2.2 How to run

```sh
git clone https://github.com/rosekelly6400/lightning-simulation-and-rendering.git
```
```sh
cd lightning-simulation-and-rendering
```
```sh
npm install
```
```sh
npm run dev
```
Copy and paste the local host link onto Google Chrome or a WebGPU compatible browser. Make sure that Graphics Acceleration is turned on in your browser's settings

### 2.3 How to use

## 3. Implementation details

### 3.1 Lightning

### 3.2 Clouds

#### Single Scattering Cloud Rendering

<img src="images/SingleScatteringDiagram.png" width="400" >

To render our clouds we implemented real time single scattering cached method following the method in the paper "Single-Scattering and Multi-Scattering in Real-time Volumetric Rendering of Clouds" (Bajkowski et al.). This method essentially consists of marching along a primary ray from the camera through the cloud and casting "shadow rays" at each step within the cloud to calculate the intensity of light from the light source at that point as shown in the diagram from the original paper above. 

To calculate the color for a given pixel we implemented the below equation from the paper.

<img src="images/cxEquation.png" width="400" >

- d_x : density of cloud at a given point
- l_g : length of ray marching step
- alpha_x : background occlusion factor of current fragment
- c_xss : base color of cloud
- i_xss : incoming light calculated from shadow ray

To implement the caching aspect of the approach by precomputing the light contribution from shadow rays cast at points on a voxel grid and storing those values in a volume texture so they could be accessed when actually performing the cloud rendering. Specifically looking at the equations below for the incoming light from a shadow ray, we calculate t_xss at each grid point since this calculation does not require the direction of the ray coming from the camera. 

<img src="images/ixssEquation.png" width="400" >

The volume texture signficantly improved our performance, although there is a small difference in the visual output of these two methods. You can notice that there is less detail in the approach using the interpolated volume texture values, but given the performance boost we found the level detail provided by the volume texture to still be satisfactory. Please see the section on the Light Volume Texture below for more details.

<img src="images/VolumeTexComparison.png" width="700" >


#### Illuminating the Cloud from Lightning

<img src="images/CloudLightningIllumination.png" width="500" >

The above paper we used to implement single scattering assumes there is a single point light source (the sun) in the scene. In order to illuminate our clouds with the lightning as a light source we combined the single scattering implementation with the concept of treating the lightning as a series of point lights from the paper A Fast Rendering Method for Clouds Illuminated by Lightning Taking into Account Multiple Scattering (Dobashi et al.) We altered the single scattering cached method to work with this approach for the lightning by calculating the cloud color contribution for each light source and recomputing the cache (our light volume texture) each frame with updated active light sources for that frame.

<img src="images/LightningPointLightDiagram.png" width="250" >

[image source: A Fast Rendering Method for Clouds Illuminated by Lightning Taking into Account Multiple Scattering (Dobashi et al.)]

### 3.3 Sound

#### FDTD

#### Thunder Pressure Profile

#### Post-processing

### 3.4 Other

### Terrain

<img src="images/terrain.png" width="500" >

We run a compute shader once to calculate a noise based height map which is then used for both the visual terrain in its vertex and fragment shaders as well as in the sound simulation where it is used to calculate the sound reflecting off the terrain.

### Profiling UI

<img src="images/profilingTab.png" width="150" >

We also implemented gpu profiling for our shaders and added a tab to our tweakpane ui that tracks their performance as the program runs.

## 4. Performance details

### 4.1 Lightning

#### Cloud Noise Volume Texture

To improve the performance of our cloud rendering, we precompute the noise used for the cloud in a single compute shader and store the noise data in a voxel grid as a volume texture. This volume texture is then accessed during ray marching steps to determine if the current marching position is inside a cloud. This signficantly improves performance as it prevents the program from having to run the noise function at each ray march step. When this was first implemented in our cloud renderer, we saw a 6.45x improvement in FPS as shown in the table below.

| FPS [Naive Noise] |	FPS [Precomputed Noise]|
| ------------- | ------------- | 
|6.6	| 42.6 |

The compute shader calculates the noise value for each corner in a voxel grid, so to use this data to get the noise value for a given position the cloud rendering shader uses the given position to calculate the indices in the buffer representing the 8 corners of the voxel that position is within, and from there trilinear interpolation is performed to interpolate to the correct noise value for the given position.

#### Cloud Light Volume Texture

Similarly to the noise volume texture described above, we also implemented a compute shader to store the lighting contribution from single scattering at each point in the grid. This follows the Single-Scattering Cached approach laid out in the paper "Single-Scattering and Multi-Scattering in Real-time Volumetric Rendering of Clouds" (Bajkowski et al.). The caching described in the paper was intended for a static light source, however, our approach differed from the paper's since our lighting is dynamic due lightning in our scene. We run the compute shader to calculate the lighting volume texture every frame using whatever the light sources are currently present in that frame (ie the sun in every frame and relevant point lights depending on the state of the lightning animation).

<img src="images/LightVolumeTextureDebug.png" width="500" >


The lighting contribution values are also calculated at each point in the voxel grid and require trilinear interpolation as described in the previous section to get the lighting contribution at a specific point. The debug image above illustrates the calculated values at each grid point. (This debug images uses a larger voxel size than we use normally to more clearly visualize the data)

We saw a large performance improvement from this approach, as shown in the graph below. While this approach requires the additional cost of the per frame compute shader to calculate the lighting grid, it more than compensates for this by using the precomputed lighting contribution values at each ray march step rather than having to cast secondary rays at each step within a cloud and ray march to calculate the lighting contribution.

<img src="images/LightVolumeTextureGraph.png" width="700" >

| # of Bolts|	Cloud Rendering w/ Light Grid (ms)|	Light Grid Computation (ms)|	Cloud Rendering Naive (ms)|
| ------------- | ------------- |  ------------- | ------------- | 
|1|	26.4|	3.48|	115.15|
|2|	33.28|	4.2|	162.49|
|3|	36.16|	14.73|	175.28|


### 4.2 Clouds

### 4.3 Sound

## 5. References

### Sound
- [Kangrui Xue, Jui-Hsien Wang, Timothy R. Langlois, Doug L. James. WaveBlender: Practical Sound-Source Animation in Blended Domains. SIGGRAPH Asia 2024 Conference Papers.](https://graphics.stanford.edu/papers/waveblender/)
- Vladimir A. Rakov, and Martin A. Uman. Lightning : Physics and Effects. Cambridge University Press, 2003. EBSCOhost, research.ebsco.com/plink/0a8fff26-7972-3343-8481-2de5277a80c6.
- Abegunawardana, Sidath & Bodhika, J.A.P. & Nanayakkara, Sankha & Sonnadara, Upul & Fernando, Mahendra & Cooray, Vernon. (2016). Frequency Analysis of Thunder Features. 

### Clouds
- Bajkowski, M., Szajerman D. Single-Scattering and Multi-Scattering in Real-time Volumetric Rendering of Clouds 2024
- Dobashi, Y., Enjyo, Y., Yamamoto, T. et al. A fast rendering method for clouds illuminated by lightning taking into account multiple scattering 2007
- Sebastien Hillaire, Physically Based Sky, Atmosphere and Cloud Rendering in Frostbite 2016
- [Andrew Schneider, Nubis Evolved 2022](https://d3d3g8mu99pzk9.cloudfront.net/AndrewSchneider/NubisEvolved/NubisEvolved-NoVideos.pdf)

### WebGPU
- [Vite](https://github.com/vitejs/vite)
  - Frontend tooling to make development and deployment easier.
  - Modified on top of the [vanilla-ts](https://vitejs.dev/guide/#trying-vite-online) setup.
  - Use [vite-raw-plugin](https://www.npmjs.com/package/vite-raw-plugin) to import spearate WGSL shader files.
- [Typescript](https://www.typescriptlang.org/docs/)
  - Compared to Javascript, the typings can help avoid a lot of common bugs. `tsc` is integrated in Vite so no more overhead for using typescript.
  - [@webgpu/types](https://www.npmjs.com/package/@webgpu/types): types for WebGPU API.
- [wgpu-matrix](https://github.com/greggman/wgpu-matrix): 3D math library for WebGPU.
- [tweakpane](https://cocopon.github.io/tweakpane/) the new dat.GUI thing.
  - [@tweakpane/core](https://www.npmjs.com/package/@tweakpane/core) for typescript support.

### Other Resources
- [webgpufundamentals WebGPU Timing Performance](https://webgpufundamentals.org/webgpu/lessons/webgpu-timing.html)
- [Web Coding Center mapAsync()](https://webcodingcenter.com/webgpu/buffers-bind-groups-and-pipeline-layouts--reading-data-back-with-mapasync.html)
- Noise Functions used were from UPenn CIS 4600/5600 Slides
- Camera control system was largely based on code from the Project4-WebGPU-Forward-Plus-and-Clustered-Deferred starting code 

```typescript
import triangleVertWGSL from './shaders/triangle.vert.wgsl';
```
