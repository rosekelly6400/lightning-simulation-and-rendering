# WebGPU Lightning + Thunder Simulation and Rendering
#### Dec 2026

[Link to Live Demo](https://rosekelly6400.github.io/lightning-simulation-and-rendering/)

<img src="images/lightningCover.gif" width="500" >

## Authors:
- Rebecca Feng | [LinkedIn](https://www.linkedin.com/in/beckyfeng0803/) | [Website](https://beckyfeng08.github.io) | [Github](https://github.com/beckyfeng08)
- Rose Kelly | [LinkedIn](https://www.linkedin.com/in/rose-kelly-b480b01a8/) | [Github](https://github.com/rosekelly6400)
- Thomas Lee | [LinkedIn](https://www.linkedin.com/in/thomas-lee-6353b5253/) | [Website](https://thomaslee03-github-io.vercel.app/) | [Github](https://github.com/Tomlee03bu)

### Tested on
- Google Chrome Version 155.0.8059.80 (Official Build) (arm64) on Apple M4 Max
- Google Chrome Version 158.0.8127.108 (64-bit) on an HP HyperX OMEN MAX Gaming Laptop with an Intel Core Ultra 9 290HX Plus and NVIDIA GeForce RTX 5070 Ti Laptop GPU
- Google Chrome Version 158.0.8127.108 (64-bit) on Windows 11, i7-13700F @ 2.10 GHz 16GB, RTX 4060-Ti 8GB (PC)

## Contents
1. [Overview](#1-overview)
2. [How to Build and Run](#2-how-to-build-and-run)
   - 2.1 [Requirements](#21-requirements)
   - 2.2 [How to run](#22-how-to-run)
   - 2.3 [How to use](#23-how-to-use)
3. [Implementation details](#3-implementation-details)
   - 3.1 [Lightning](#31-lightning)
   - 3.2 [Clouds](#32-clouds)
   - 3.3 [Sound](#33-sound)
   - 3.4 [Other](#34-other)
4. [Performance details](#4-performance-details)
   - 4.1 [Lightning](#41-lightning)
   - 4.2 [Clouds](#42-clouds)
   - 4.3 [Sound](#43-sound)
5. [References](#5-references)

## 1. Overview
This project explores real time WebGPU-accelerated lightning, cloud, and thunder simulation and rendering with procedural terrain. The editing phase and the cloud and lightning rendering run in real-time, while the thunder sound is baked into the simulation, and is played back during the animation phase with the clouds and lightning. 
Storm simulation has potential uses in flight simulators and games; our project is a proof of concept for how lightning and thunder could be generated in interactive applications like these in a web browser. 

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

The app opens in the scene editor. On the right hand side you can access various parameters to change the lighting and clouds. In the viewport you can also click near a bolt's main channel to select it, then drag a colored axis handle to move its start or end point along that world axis.

You can either choose **Animate** to play the scene with the sound or **Animate without sound** to visualize how the animation will look. Use **Replay** to restart playback.

[https://github.com/user-attachments/assets/1569b49e-00cf-48b4-8289-3a6e3f73c032](https://github.com/user-attachments/assets/6f9eb7fd-ca82-4647-98af-386b7b1a21da)

## 3. Implementation details

### 3.1 Lightning

#### Lightning bolt generation and storage

We generate bolts with a GPU implementation of space colonization by Reis and Fernandes. Each bolt starts with a pair of endpoints and a seeded cloud of attractor points sampled in a cylinder around the line between them. A WebGPU compute shader grows the main channel from its start point, one node at a time. At each step, it deactivates attractors within the deletion radius and averages the directions toward the remaining attractors within the influence radius. It then blends that direction with a direction toward the endpoint. When no usable attractor direction remains, the tip takes an angled step toward the endpoint. Growth stops once the tip is close enough to the endpoint or the channel runs out of node capacity. Secondary channels grow from the main channel, and tertiary channels grow from secondary channels.

We store the nodes in a flat GPU buffer. Each node holds its 3D position, parent index, channel index, depth, and a reference to where its branch attaches to the main channel. Channel records track the endpoints and the ranges of nodes and attractors. The vertex shader draws directly from the compute output by pairing each node with its parent. We also export the main channel as an ordered list of points for cloud illumination and thunder. The editor uses a CPU copy of those points for selection and splitting.

![Diagram](images/diagramforlightninggen.png)

The diagram shows how attractor points guide new branches and how the algorithm removes nearby attractors before the next growth step.

#### Splitting the bolt path

To give the editor more control over the path of a lightning bolt, we wanted a feature where the user could select a lighting bolt and split it up into smaller lighting bolts and the start and end points now act as control points to change the shape of the lighting bolt. To segment our main bolt, we measure the distance along its sampled primary channel and place three new endpoints at 25%, 50%, and 75% of that distance. We interpolate between adjacent samples at each split and regenerate four connected sections.

![Splitting a lightning bolt into four connected sections in the editor](images/splittingexample.gif)

During playback, each section takes a share of the reveal time proportional to the distance between its endpoints. A branch begins to appear when the main channel reaches its attachment point and finishes revealing by the end of its section. Once the full strike (a main lightning bolt that has been divided into smaller lighting bolts) is visible, all four sections fade together.

We join the main channel points into a single path for cloud illumination, keeping one copy of each shared endpoint. The thunder solver uses the same path with each sample’s pressure and emission time to produce one recording for the full strike.

#### Camera-facing bolt geometry

We wanted the main channel to appear thicker than its branches, so we switched from a line list with two vertices per segment to a triangle list with six. The vertex shader projects both endpoints and offsets them along the perpendicular to the segment in screen space. The resulting camera facing quad has a consistent pixel width. We use channel index 0 to give the main channel a width of four pixels and draw the branches at one pixel.

| Lines | Camera-facing quads | Quads with bloom |
| --- | --- | --- |
| <img src="images/NoThickness.png" alt="Lightning drawn with thin lines" width="230"> | <img src="images/thickness.png" alt="Lightning with a thicker main channel and thin branches" width="230"> | <img src="images/bloom.png" alt="Lightning with a glow around the main channel and branches" width="230"> |

#### Bloom and fading

<video controls src="20261207-0247-26.0048101.mp4" title="Title"></video>To make the strike glow, the volumetric pass writes the visible bolt contribution to a separate texture after accounting for terrain occlusion and cloud density. A fullscreen fragment shader applies a weighted blur to that texture and adds the halo back to the scene.

After the reveal, the bolt's brightness falls linearly over the configured fade duration. This dims the bloom and reduces the light the bolt contributes to the clouds. The scene composite also uses brightness as the blend weight for the visible bolt, so the terrain and clouds behind it become visible again as it fades.

| Fade off | Fade on |
| --- | --- |
| <img src="images/nofade.gif" alt="Lightning strike playback with fading disabled" width="260"> | <img src="images/fade.gif" alt="Lightning strike playback with fading enabled" width="260"> |

#### Bolt selection and gizmos

We draw a gizmo at each endpoint of the selected bolt. The gizmo vertex shader expands the projected world-axis handles into screen-space quads, just as it does for the bolt geometry. A fragment shader colors the axes, and we draw the gizmos after bloom so the handles stay visible over the scene. When a click misses the handles, we project the bolts’ main-channel segments into screen space and select the closest one within 10 pixels.

![Selecting a lightning bolt and moving an endpoint with its 3D gizmo](images/boltandgizmo.gif)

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

Our sound simulation is physically inspired, using a 2D finite difference time domain method to update pressure and velocities within the air, and also referencing real thunder acoustic pressure profiles. We use a WebGPU compute shader to simulate sound.

#### FDTD
---
Relevant code: 
- src/shaders/sound/fdtd_2d.cs.wgsl
- src/sound/fdtd_2d.ts
- src/shaders/sound/fdtd_3d.cs.wgsl
- src/sound/fdtd_3d.ts
- src/sound/fdtd.ts

We used the finite difference time domain (FDTD) method in order to simulate sound, inspired by the 2024 SIGGRAPH paper Waveblender by Xue et al. 2024. However, instead of a 3D FDTD grid that the original paper uses, we decided to use an 2D grid to be able to simulate over large distances that thunder sound requires. Deprecated 3D FDTD code is also included in the codebase for reference. The update equations that we use are the same as the paper's:

$$
p^{n+1} = p^{n} - \rho_0 c_0^2 \,\tilde{\nabla}\cdot \mathbf{v}^{n+1/2}\,\Delta t
$$

$$
\mathbf{v}^{n+1/2} = (1-\beta)\left(\mathbf{v}^{n-1/2} - \frac{\tilde{\nabla} p^{n}}{\rho_0}\,\Delta t\right) + \beta\,\mathbf{v}_b^{n+1/2}
$$

We update the pressures $p$ and velocities $v$ at each time step. The pressures are defined at the center of each grid cell whereas the velocities are defined at the cell faces (thus, the 1/2 index).
- $\rho_0$ acoustic medium density (1.204 kg/m^3 for air)
- $c_0$ speed of sound (343.2 m/s for air)
-  $\Delta t$ timestep (seconds)
- $`\tilde{\nabla}`$ discrete gradient operator
- $\beta$ - "blending factor" , 0 for air, 1 for solid

We defer the reader to the paper (linked below in references) for further details regarding FDTD and sound simulation semantics.


Here are the values we use as input to our grid, as well as other relevant features:
- cell width (dx)
  - set to 0.15 meters, yields good results between 0.1 to 0.3 meters. Caveat is trading off resolution for time it takes to simulate everything (smaller/better resolution => longer to simulate + better quality in output sound, larger/worse res => shorter to simulate + worse quality in output sound)
- simulation timestep (dt)
  - dt is determined by the Courant-Friedrichs-Lewy (CFL) condition to ensure stability in our simulation, where
    $`c\,\Delta t \le \frac{\Delta x}{\sqrt{\eta}}`$ 
    $c$: speed of sound= 343.2 m/s, $\Delta t$: dt,  $\Delta x$: dx, $\eta$: number of dimensions (2 for 2D, 3 for 3D)
  - for our simulation, dt =  3.091* 10^-4 seconds for dx = 0.15 meters
- Number of iterations
  - typically we set this value to 20,000 iterations ~= 6 seconds of simulation
- Perfectly matched layer (PML)
  - Similar to Xue et al. 2024, we use a PML with padding of 8 to prevent the sound from reflecting off the boundaries. We do not set any solid data or inject pressure into the padding 

To provide a sense of scale, the lightning bolts in our simulation are typically around 500 meters - 1km long. Given an average camera distance from the center of the bolt to also be around 500 meters - 1km, the dimensions in terms of grid cells are ~3000 by 3000 to 6000 by 6000 ~= 36,000,000 cells.

#### FDTD Compute pipeline
---
Relevant code: 
- src/shaders/sound/fdtd_2d.cs.wgsl
- src/sound/fdtd_2d.ts

The FDTD simulation is executed by a compute shader. The compute pipeline is:
for t in [0, number of total iterations]
1. inject sound sound sources at time/index t (if there are any to inject)
2. update velocities across the grid
3. update pressures across the grid
4. at microphone position p, record the audio into a buffer at index t (read the pressure at position p)

After the loop finishes, copy back the recording back to the CPU for postprocessing and playback. 

The compute pipeline execution specifically is in the start_simulation function in fdtd_2d.ts, and the entirety of fdtd_2d.cs.wgsl (WGSL compute shader)

Here is a depiction of the FDTD 2D grid in action:

| num iterations | 1 | 100 | 1000 |
| --- | --- | --- | --- |
| timestamp in simulation (ms)| 0.309 | 30.9 | 309 |
| Pressures grid in simulation|![iteration1](images/README/thundersim1.png) | ![iteration1](images/README/thundersim100.png) | ![iteration1](images/README/thundersim1000.png) | 



#### Pipeline to put Thunder onto FDTD Grid
---
Relevant code:
- src/sound/thunder_sound_solver_2d.ts
- src/sound/thunder_sound.ts
- src/sound/units.ts

After the main lightning bolt is generated, we take a set of sampled points along the length of the bolt in world space, and buffer them to create a ThunderSound object (inside thunder_sound.ts). The ThunderSound object holds the world positions, pressures, and times at which the pressures get injected into the FDTD grid. The times are all set to 0 for each point, since the FDTD grid is instantiated at the creation of each lightning bolt.

The ThunderSoundSolver2D object inside thunder_sound_solver_2d.ts acts as a wrapper for the FDTD solver. It takes as input the camera position and the ThunderSound object, then creates a 2D plane that slices along the two. It is oriented such that it is perpendicular to the xz plane (the y axis goes along the 2D plane). A FDTD grid is dynamically from the 2D plane making sure that the camera, entire lightning bolt, ground, and the PML padding is encapsualted in the grid. The camera position in grid space acts as the microphone position in the FDTD grid. The solid data is also written to the grid (to account for reflections/absorption from the ground) by taking the cross section of the solid that intersects the 2D plane (set_solid function). The lightning is also projected to the 2D cross section by using a world to grid projection matrix that is created after determining the dimensions, orientation, and placement of the 2D plane.



#### Thunder Pressure Profile
---
Relevant code:
- src/shaders/sound/fdtd_2d.cs.wgsl

When buffering the ThunderSound data into the GPU, we are only given a set of points sampled along the bolt. Thus, on the GPU, we inject the pressures along the segment defined by point i and point i + 1 ( think of it as a line with some thickness from one point to another, or a cylinder from one end point to another in 3D), given a pressure profile defined radially from the cylinder/line.

There are two pressure profiles implemented. One is an N shaped profile for the acoustic pressure described in the Lightning: Physics and Effects textbook, and the other that uses a Gaussian kernel for procedural testing purposes, shown below:

![gaussian](/images/README/gaussianprofile.png)
The white refers to the magnitude of pressures injected along the bolt, visualized at timestep 1. The red dot is our microphone/camera

![gaussian](/images/README/physicalprofile.png)
The pressure appear like this for the N shaped profile.

Here's what the two sound like in comparison:

| Gaussian | N-shaped |
| --- | --- |
| [Listen to audio](/images/README/gaussian.wav) |[Listen to audio](/images/README/physical.wav) |

#### Details regarding the N-shaped pressure profile:
A lot of the values regarding the N shaped profile are hardcoded based on the values stated in Chapter 11 of Lightning: Physics and Effects and largely follows Few's theory for acoustic thunder. In addition, the pressures injected into our simulation are purely the acoustic pressures, and not the thermodynamically driven pressures (that contribute to the shockwave going at ultrasonic speeds. no we do not simulate that).

Here is a screenshot of the N shaped pressure profile from Chapter 11 of Lightning: Physics and Effects page 380:

![nshape from textbook](/images/README/nshape.png)


We will defer the reader to Chapter 11 of Lightning: Physics and Effects for more details regarding the justificaion of the N shaped pressure profile, and how to derive those values. For here, we will just state out the variables used to create the N shape profile from the 2D FDTD compute shader, their values, and a short description.

- Relaxation radius (R0)
  - thermodynamic expansion is done within this radius. For the purposes of our simulation, this is the point where we begin our acoustic wave.
  - According to the book, R0 is typically between 0.55 to 1.8 meters. For the purposes of resolution, we set R0 to 1.8 meters
- Overall wave length (nwav_len)
  - the overall length of the profile. Set to 2.6R0 by the analysis of Few and computed by [Brode 1956 ](https://www.rand.org/content/dam/rand/pubs/research_memoranda/2009/RM1825.pdf)
- Shock cells (SHOCK_CELLS)
  -  shock front is smoothed over this many cells to limit ringing in final signal
- trough (trough_t)
  - used to procedurally generate the N shape signal. Determines how much dip vs spike (shock) there is in the N wave profile
  - Set to 0.44
- negative ratio (neg_ratio)
  - determines how deep the trough is. 
  - Set to 0.55

#### Post-processing
---
Our sample frequency is $f = 1 / dt$. Due to the Nyquist limit, only the frequencies $< f / 2$ are reliable and unaliased. After analyzing the power spectrum and from listening to the audio, we decided it was better to keep the frequencies $<f / 4$. We therefore apply a low pass filter to keep frequencies from 0 to f / 4.

Here is a spectrum of our exported .wav file, before the low pass filter. Our sample frequency is 2404 Hz. Any frequencies beyond that you see in the power spectrum is due to spectral leakage.

![power psectrum](/images/README/power.png)
The red line indicates our sample frequency (2404 Hz), the orange line indicates the Nyquist limit frequency (1202 Hz), and the green line indicates our cutoff frequency (601 Hz). Anything above 601 Hz is attenuated, and we keep signals from 0 to 601 Hz in the final recording. Feel free to listen and compare below:

| Unfiltered audio | Low pass filtered |
| --- | --- |
| [Listen to audio](/images/README/unfiltered.wav) |[Listen to audio](/images/README/filtered.wav) |
### 3.4 Other

### Terrain

<img src="images/terrain.png" width="500" >

We run a compute shader once to calculate a noise based height map which is then used for both the visual terrain in its vertex and fragment shaders as well as in the sound simulation where it is used to calculate the sound reflecting off the terrain.

### Profiling UI

<img src="images/profilingTab.png" width="150" >

We also implemented gpu profiling for our shaders and added a tab to our tweakpane ui that tracks their performance as the program runs.

## 4. Performance details
<img src="images/PerFrameProfiling.png" width="900" >

### 4.1 Lightning

#### Bolt thickness and bloom

We wanted to see how much thicker bolts and bloom changed the cost of rendering the whole scene. We tested all four combinations with three bolts at 2560 by 1468 over the same 240 animation frames. For each frame, we added up the GPU pass timings in the capture and averaged those totals over the run. We used lines with bloom off as the baseline and set bloom strength to 2 for the runs with bloom on.

| Bolt geometry | Bloom | Mean measured GPU time per frame (ms) | Change from baseline (ms) |
| --- | --- | ---: | ---: |
| Lines | Off | 104.55 | 0.00 |
| Quads | Off | 104.67 | +0.12 |
| Lines | On | 105.27 | +0.72 |
| Quads | On | 105.35 | +0.80 |

As we expected, both changes increased the measured GPU time in the rerun. Switching from lines to quads tripled the vertex count per segment and raised the total by 0.12 ms with bloom off. With both effects enabled, the total was 0.80 ms above the baseline.

What surprised us was how much more time went into the glow than into drawing the bolt. The bloom pass averaged 0.79 ms, while the bolt draw was around 0.05 ms. We theorize that this happened because the bolt covers only a small part of the image, but the bloom shader applies a 10 x 10 blur across the entire frame, taking 100 weighted texture samples per pixel even far from the bolt.

#### Cloud summary and playback

The **Lightning Encode Cloud Summary** pass copies each generated bolt’s main channel points into a shared GPU buffer. It records where the points start, how many there are, and when the bolt reveals so the cloud renderer can light the clouds as the strike grows. The thunder solver uses the same main channel path with its own pressure and timing data. We expected this setup to cost more with additional bolts, but it stayed under a millisecond in all three profiles. It took 0.26 ms in the one and two bolt runs and 0.60 ms in the three bolt run.

#### Bolt generation pipeline comparison

We wanted to see whether starting branches earlier would speed up bolt generation. In our **level-by-level** pipeline, we finish the primary channels first. Once that geometry is ready, we grow all the secondary branches and then use those to grow the tertiary branches.

For the **indirect dispatch** prototype, we grew the primary channels in batches and checked after each batch for places where secondary branches could start. We initialized those branches and used an indirect dispatch to give each one its own workgroup. Once the secondary branches had grown enough, we ran the same check for tertiary branches. That let us start growing new branches while the primary and secondary channels were still active.

| Generation approach | Total generation time |
| --- | ---: |
| Level by level | 35.155 ms |
| Indirect dispatch | 35.603 ms |

Level-by-level generation finished 0.448 ms sooner in this comparison, so we kept it for the final implementation. We measured total generation time, which leaves the individual cost of the prototype’s eligibility checks and indirect dispatches open.

#### Editing and animation performance

When editing with no animation, we wanted the preview to be responsive, so our editing mode shows each lighting bolt fully revealed and skips thunder preparation. We keep the same cloud density field so we can still see where clouds obscure the bolt, however we simplify the shading of the clouds by having a fixed color, which lets us skip the light grid computation and full scattering calculations while editing.

We captured 240 frames per run at 2560 x 1468 with thickness and bloom enabled in both modes to visualize the performance increases.

| Bolts | Animation cloud render avg. | Editing cloud render avg. | Reduction in editing mode |
| ---: | ---: | ---: | ---: |
| 1 | 55.47 ms | 31.15 ms | 24.32 ms (44%) |
| 2 | 76.45 ms | 31.13 ms | 45.32 ms (59%) |
| 3 | 90.84 ms | 31.09 ms | 59.75 ms (66%) |

### 4.2 Clouds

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

### 4.3 Sound

All performance metrics will be performed with respect to the GPU.

#### Requesting minimum device limits
The WebGPU default device limits were overall too small to simulate sound sound - mostly, we needed a larger storage buffer size and invocations per workgroup. Thus, we increased it such that our max storage buffer size is 2048 MiB, and 1024 max invocations per work group. Across all of the comptuers tested, this allows us to use up to 134,217,728 cells (however, in below sections, we are able to test on a 4096 MiB max buffer size computer).

#### 2D vs 3D performance
---
We compared the performance between a 2D and 3D FDTD grid for a single iteration, averaged over 1000 iterations. Both solvers simulate over 261,000,000 cells. Recoridng and injecting sound into the grid had negligible performance impact, so we highlight the time it takes to compute the pressures and velocities.

![fdtd performance breakdown](images/README/fdtd_breakdown.png)

A 2D grid, despite having the same number of cells to simulate, seems to perform 1.6 times faster.

#### Justification for using a 2D FDTD over 3D 
---
Although performance is one thing, our justification for why we decided to use a 2D grid over a 3D one is largely due to the distance that our computers can feasibly simulate over. When determining whether we wanted to move forth with a 2D vs a 3D grid, we decided on a 2D grid, trading off for quality of the final simulated sound due to the extra dimension in 3D giving better resolution. Since thunder is expected to be simulated over long distances - around the order of hundreds of meters in our simulation, we needed to make sure that as many cells goes into capturing the distance from the camera to the bolt. 

Given a 0.2 meter cell and 10,000 iterations, this would provide up to 601 Hz signal after the low pass filter, and 4 seconds worth of simulation in a 2D grid, whereas in a 3D grid, we would yield only 3.4 seconds of simulation, and give us up to 736 Hz after the filtering. A 2D grid, utilizing the maximum amount of cells, can allow for a grid with dimensions 3km by 3km. Whereas for a 3D grid, can only give us 119 by 119 by 119 meters - not feasible for lightning, which stretches up to 5km long (for purposes of our simulation, we shorten our lightning to 500m - 1km).

 However, using the maximum amount of cells for our simulation makes it way too slow to compute out the sound in a reasonable amount of time, making it all the better to use a 2D grid. 

#### How performance scales with # of cells in grid
---
These performance metrics are taken with respect to a 2D FDTD grid.
![cellsvtime](images/README/cellsvfdtd.png)

As expected, as the number of cells increases in our grid, the time to complete an iteration increase linearly, since we are only able to dispatch a total of 1024 threads at a time. However, when the number of cells were smaller, around the same order of magnitude as the nubmer of threads, the time to simulate each iteration plateaued out:
![cellsvtime](images/README/cellsvfdtd2.png)



## 5. References

### Lightning

- Nuno Reis and António Ramires Fernandes. 2022. [Using a Space Colonization Algorithm for Lightning Simulation](https://www.researchgate.net/publication/366487453_Using_a_Space_Colonization_Algorithm_for_Lightning_Simulation). International Conference on Graphics and Interaction.
- Greg James and John O'Rorke. [Real-Time Glow](https://developer.nvidia.com/gpugems/gpugems/part-iv-image-processing/chapter-21-real-time-glow). GPU Gems, Chapter 21.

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

## Milestone Presentations
[Pitch Deck](https://docs.google.com/presentation/d/1z63Aiqth9w3HjYu80xEeQNCAP_uNZiOzYXh20V2JsX8/edit)

[Milestone 1](https://docs.google.com/presentation/d/12B1IZsNl3kTn_i0g4WiUMDlaErS8HOkkwJwEn2bmcS0/edit?ouid=108090094147708662807&usp=slides_home&ths=true)

[Milestone 2](https://docs.google.com/presentation/d/1qWXmRZYC3U7r_pVt39lf2-ovD0hcPKAdDYDPv1-uAm4/edit?slide=id.h7e90734e9f8c9fdf_0_3#slide=id.h7e90734e9f8c9fdf_0_3)

[Milestone 3](https://docs.google.com/presentation/d/1lf1e7f2gmZ_ziYzgOnh8cxAPRVkextteqFak7sDBHYM/edit?slide=id.h7e90734e9f8c9fdf_0_3#slide=id.h7e90734e9f8c9fdf_0_3)

[Final Presentation](https://docs.google.com/presentation/u/0/d/1Ewx2xfBDi-OrNUvNkhtcGqheeZUNdCki/edit?usp=slides_home&ths=true&rtpof=true)
