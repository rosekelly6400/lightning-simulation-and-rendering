
struct CameraUniforms {
    viewProjMat: mat4x4f,
    viewMat: mat4x4f,
    invProjMat: mat4x4f,
    nClip: f32,
    fClip: f32,
    screenX: f32,
    screenY: f32,
    cameraUp: vec4f,
    cameraRight: vec4f,
    cameraFront: vec4f,
    cameraPos: vec4f,
    pixelSize: vec4f
}

struct CloudTextureSet {
    numElements: u32,
    rowSize: u32,
    rowSizeY: u32,
    cloudTexture: array<f32>
}

struct LightTextureSet {
    numElements: u32,
    rowSize: u32,
    rowSizeY: u32,
    cloudTexture: array<f32, 340*340*70>,
    lightningTexture1: array<f32, 340*340*70>,
    lightningTexture2: array<f32, 340*340*70>,
    lightningTexture3: array<f32, 340*340*70>,
    lightningTexture4: array<f32, 340*340*70>,
    lightningTexture5: array<f32, 340*340*70>,
    lightningTexture6: array<f32, 340*340*70>,
    lightningTexture7: array<f32, 340*340*70>,
    lightningTexture8: array<f32, 340*340*70>,
    lightningTexture9: array<f32, 340*340*70>,
    lightningTexture10: array<f32, 340*340*70>,
    lightningTexture11: array<f32, 340*340*70>,
    lightningTexture12: array<f32, 340*340*70>,
    lightningTexture13: array<f32, 340*340*70>,
    lightningTexture14: array<f32, 340*340*70>,
    lightningTexture15: array<f32, 340*340*70>,
}

struct BoltOffset {
    pointOffset: u32,
    pointCount: u32,
    timingIndex: u32,
    padding: u32,
};

struct BoltTiming {
    appearAt: f32,
    duration: f32,
    maximumDepth: f32,
    ready: f32,
};

struct LightningPlayback {
    time: f32,
    disappearAfter: f32,
    stayVisible: f32,
    padding: f32,
};

// NOTE we use a struct so that we can have our pass output 2 outputs that go to diff locations
struct Output {
    @location(0) sceneColor: vec4f,
    @location(1) bloomSource: vec4f,
};

@group(${bindGroup_uniforms}) @binding(0) var<uniform> cameraUniforms: CameraUniforms;
@group(${bindGroup_uniforms}) @binding(1) var<storage, read>  cloudTextureSet: CloudTextureSet;
@group(${bindGroup_uniforms}) @binding(2) var<storage, read>  lightGridTextureSet: LightTextureSet;
@group(${bindGroup_uniforms}) @binding(3) var<storage, read> lightningPositions: array<vec4f>;
@group(${bindGroup_uniforms}) @binding(4) var<storage, read> lightningTiming: array<BoltTiming>;
@group(${bindGroup_uniforms}) @binding(5) var<storage, read> lightningBoltList: array<BoltOffset>;
@group(${bindGroup_uniforms}) @binding(6) var<uniform> lightningPlayback: LightningPlayback;

@group(1) @binding(0) var lightningPositionTex: texture_2d<f32>;
@group(1) @binding(1) var lightningPositionTexSampler: sampler;
@group(1) @binding(2) var landPositionTex: texture_2d<f32>;
@group(1) @binding(3) var landPositionTexSampler: sampler;
@group(1) @binding(4) var landColorTex: texture_2d<f32>;
@group(1) @binding(5) var landColorTexSampler: sampler;

struct FragInput
{
    @builtin(position) fragPos: vec4f,
    @location(0) vertPos: vec4f,
}

fn random3( p : vec3f) -> vec3f {
    return fract(
                sin(
                    vec3(
                        dot(p, vec3(127.1, 311.7, 382.1)),
                        dot(p, vec3(269.5,183.3f, 472.2)),
                        dot(p, vec3(129.5,122.3f, 264.1))
                    ))
                 * 43758.5453f);
}

fn surflet(p: vec3f, gridPoint: vec3f) -> f32
{
    var t2 = abs(p - gridPoint);


    var tX = 1 - 6 * pow(t2.x, 5.0) + 15 * pow(t2.x, 4.0) - 10 * pow(t2.x, 3.0);
    var tY = 1 - 6 * pow(t2.y, 5.0) + 15 * pow(t2.y, 4.0) - 10 * pow(t2.y, 3.0);
    var tZ = 1 - 6 * pow(t2.z, 5.0) + 15 * pow(t2.z, 4.0) - 10 * pow(t2.z, 3.0);

    var gradient = random3(gridPoint) * 2.f - vec3(1.f);
    var diff = p - gridPoint;

    var height = dot(diff, gradient);
    return height * tX * tY * tZ;
}

fn PerlinNoise(uvw: vec3f) -> f32 // assumes the point
{
    var surfletSum = 0.f;
    for(var dx = 0; dx <= 1; dx++) 
    {
      for(var dy = 0; dy <= 1; dy++) {
            for (var dz = 0; dz <= 1; dz++) {
                surfletSum += surflet(uvw, floor(uvw) + vec3f(f32(dx), f32(dy), f32(dz))); // we are checking for a point uvw
            }
      }
    }
    return surfletSum;
}

fn noise2D(pos: vec2f) -> f32 {
  return fract(sin( dot(pos, vec2f(127.1, 311.7)) )
    * 43758.5453);

}

fn noise3D(pos: vec3f) -> f32 {
  return fract(sin( dot(pos, vec3f(127.1, 311.7, 251.7)) )
    * 43758.5453);

}


fn WorleyNoise(uvInput: vec3f) -> f32 {
  let uv = uvInput * 10.0;
  let uvInt = floor(uv);
  let uvFract = fract(uv);
  var minDist = 1.0; 
  for(var z = -1; z <= 1; z++) {
    for(var y = -1; y <= 1; y++) {
      for(var x = -1; x <= 1; x++) {
        let neighbor = vec3f(f32(x), f32(y), f32(z));
        let point = random3(uvInt + neighbor);
        let diff = neighbor + point - uvFract;
        let dist = length(diff);
        minDist = min(minDist, dist);
      }
    }
  }
  return 1.0;
}

fn interpNoise2D(x: f32, y: f32) ->f32 {
  var intX = floor(x);
  var fractX = fract(x);
  var intY = floor(y);
  var fractY = fract(y);
  var v1 = noise2D(vec2(intX, intY));
  var v2 = noise2D(vec2(intX + 1, intY));
  var v3 = noise2D(vec2(intX, intY + 1));
  var v4 = noise2D(vec2(intX + 1, intY + 1));
  var i1 = mix(v1, v2, fractX);
  var i2 = mix(v3, v4, fractX);
  return mix(i1, i2, fractY);
}

fn interpNoise3D(x: f32, y: f32, z: f32) ->f32 {
  var intX = floor(x);
  var fractX = fract(x);
  var intY = floor(y);
  var fractY = fract(y);
  var intZ = floor(z);
  var fractZ = fract(z);

  var v1 = noise3D(vec3(intX, intY, intZ));
  var v2 = noise3D(vec3(intX + 1, intY, intZ));
  var v3 = noise3D(vec3(intX, intY + 1, intZ));
  var v4 = noise3D(vec3(intX + 1, intY + 1, intZ));

  var v5 = noise3D(vec3(intX, intY, intZ + 1));
  var v6 = noise3D(vec3(intX + 1, intY, intZ + 1));
  var v7 = noise3D(vec3(intX, intY + 1, intZ + 1));
  var v8 = noise3D(vec3(intX + 1, intY + 1, intZ + 1));

  var i1 = mix(v1, v2, fractX);
  var i2 = mix(v3, v4, fractX);

  var i3 = mix(v5, v6, fractX);
  var i4 = mix(v7, v8, fractX);
  
  var i5 = mix(i1, i2, fractY);
  var i6 = mix(i3, i4, fractY);

  return mix(i5, i6, fractZ);
}

fn fbm(x: f32, y: f32) ->f32 {
  var total = 0.0f;
  var persistence = 0.5f;
  var octaves = 8;
  var freq = 2.f;
  var amp = 0.5f;
  for(var i = 1; i <= octaves; i++) {
    total += interpNoise2D(x * freq,
    y * freq) * amp;

    freq *= 2.f;
    amp *= persistence;
  }
  return total;
}

fn fbm3D(x: f32, y: f32, z: f32) ->f32 {
  var total = 0.0f;
  var persistence = 0.5f;
  var octaves = 8;
  var freq = 0.5f;
  var amp = 0.5f;
  for(var i = 1; i <= octaves; i++) {
    total += interpNoise3D(x * freq,
    y * freq, z * freq) * amp;

    freq *= 2.f;
    amp *= persistence;
  }
  return total;
}

fn WorleyNoise3D( uvw : vec3f,  scale : f32) -> f32{
    var uv = uvw* scale; 
    var uvInt = floor(uv);
    var uvFract = fract(uv);
    var minDist = 2.0; 
    for(var z = -1; z <= 1; z++) {
      for(var y = -1; y <= 1; y++) {
          for(var x = -1; x <= 1; x++) {
              var neighbor = vec3(f32(x), f32(y), f32(z));
              var point = random3(uvInt + neighbor);
              //point = 0.5 + 0.5*sin(u_Time * 0.02 + 6.283*point);
              var diff = neighbor + point - uvFract;
              var dist = length(diff);
              minDist = min(minDist, dist);
          }
      }
    }
    return minDist;
}

fn random1(p : f32) -> f32 {
    return fract(sin(p * 127.1) * 43758.5453);
}

fn convertVec3ToCloudTexIndexOriginal(pos: vec3f) -> i32 {
  var halfRow = 0.5*f32(cloudTextureSet.rowSize);
  var halfRowY = 0.5*f32(cloudTextureSet.rowSizeY);
  var factoredPos = pos*34.0;
  return i32(floor(factoredPos.x+halfRow) + floor(factoredPos.y+halfRowY)*f32(cloudTextureSet.rowSize) + floor(factoredPos.z+halfRow)*f32(cloudTextureSet.rowSize*cloudTextureSet.rowSizeY));
}

fn convertVec3ToCloudTexIndex(pos: vec3f) -> i32 {
  return i32(floor(pos.x) + floor(pos.y)*f32(cloudTextureSet.rowSize) + (floor(pos.z)*f32(cloudTextureSet.rowSize*cloudTextureSet.rowSizeY) % f32(cloudTextureSet.rowSize*cloudTextureSet.rowSizeY*cloudTextureSet.rowSize)));
}

fn trilinearInterpolatePosToTexture(pos: vec3f) -> f32 {
  var halfRow = 0.5*f32(cloudTextureSet.rowSize);
  var halfRowY = 0.5*f32(cloudTextureSet.rowSizeY);
  var factoredPos = pos*34.0;
  var flooredPos = vec3(floor(factoredPos.x+halfRow), floor(factoredPos.y+halfRowY), floor(factoredPos.z+halfRow));

  // Prevent Tiling
  if(flooredPos.x > f32(cloudTextureSet.rowSize) || flooredPos.y > f32(cloudTextureSet.rowSizeY) || flooredPos.z > f32(cloudTextureSet.rowSize) ||
  flooredPos.x < 0.0 || flooredPos.y < 0.0 || flooredPos.z < 0.0) {
    return 0.0;
  }

  var corner_000 = convertVec3ToCloudTexIndex(vec3(flooredPos.x, flooredPos.y, flooredPos.z));
  var corner_100 = convertVec3ToCloudTexIndex(vec3(flooredPos.x+1, flooredPos.y, flooredPos.z));

  var corner_001 = convertVec3ToCloudTexIndex(vec3(flooredPos.x, flooredPos.y, flooredPos.z+1));
  var corner_101 = convertVec3ToCloudTexIndex(vec3(flooredPos.x+1, flooredPos.y, flooredPos.z+1));

  var corner_010 = convertVec3ToCloudTexIndex(vec3(flooredPos.x, flooredPos.y+1, flooredPos.z));
  var corner_110 = convertVec3ToCloudTexIndex(vec3(flooredPos.x+1, flooredPos.y+1, flooredPos.z));

  var corner_011 = convertVec3ToCloudTexIndex(vec3(flooredPos.x, flooredPos.y+1, flooredPos.z+1));
  var corner_111 = convertVec3ToCloudTexIndex(vec3(flooredPos.x+1, flooredPos.y+1, flooredPos.z+1));

  var x_lerp = factoredPos.x- floor(factoredPos.x);
  var interp_100 = mix(cloudTextureSet.cloudTexture[corner_000], cloudTextureSet.cloudTexture[corner_100], x_lerp);
  var interp_101 = mix(cloudTextureSet.cloudTexture[corner_001], cloudTextureSet.cloudTexture[corner_101], x_lerp);

  var interp_110 = mix(cloudTextureSet.cloudTexture[corner_010], cloudTextureSet.cloudTexture[corner_110], x_lerp);
  var interp_111 = mix(cloudTextureSet.cloudTexture[corner_011], cloudTextureSet.cloudTexture[corner_111], x_lerp);

  var y_lerp = factoredPos.y- floor(factoredPos.y);
  var interp_020 = mix(interp_100, interp_110, y_lerp);
  var interp_022 = mix(interp_101, interp_111, y_lerp);

  var z_lerp = factoredPos.z- floor(factoredPos.z);
  var final_interp = mix(interp_020, interp_022, z_lerp);


  return final_interp;
}

fn getLightPosDebug(pos: vec3f, index: i32) -> f32 {
  var halfRow = 0.5*f32(lightGridTextureSet.rowSize);
  var halfRowY = 0.5*f32(lightGridTextureSet.rowSizeY);
  var factoredPos = pos*34.0;
  var flooredPos = vec3(floor(factoredPos.x+halfRow), floor(factoredPos.y+halfRowY), floor(factoredPos.z+halfRow));

  // Prevent Tiling
  if(flooredPos.x > f32(lightGridTextureSet.rowSize) || flooredPos.y > f32(lightGridTextureSet.rowSizeY) || flooredPos.z > f32(lightGridTextureSet.rowSize) ||
  flooredPos.x < 0.0 || flooredPos.y < 0.0 || flooredPos.z < 0.0) {
    return 0.0;
  }

  var corner_000 = convertVec3ToCloudTexIndex(vec3(flooredPos.x, flooredPos.y, flooredPos.z));
  return lightGridTextureSet.cloudTexture[corner_000];
}

fn trilinearInterpolatePosToLightTexture(pos: vec3f, lightText: ptr<storage, array<f32, 340*340*70>, read>) -> f32 {
  var halfRow = 0.5*f32(lightGridTextureSet.rowSize);
  var halfRowY = 0.5*f32(lightGridTextureSet.rowSizeY);
  var factoredPos = pos*34.0;
  var flooredPos = vec3(floor(factoredPos.x+halfRow), floor(factoredPos.y+halfRowY), floor(factoredPos.z+halfRow));

  // Prevent Tiling
  if(flooredPos.x > f32(lightGridTextureSet.rowSize) || flooredPos.y > f32(lightGridTextureSet.rowSizeY) || flooredPos.z > f32(lightGridTextureSet.rowSize) ||
  flooredPos.x < 0.0 || flooredPos.y < 0.0 || flooredPos.z < 0.0) {
    return 0.0;
  }

  var corner_000 = convertVec3ToCloudTexIndex(vec3(flooredPos.x, flooredPos.y, flooredPos.z));
  var corner_100 = convertVec3ToCloudTexIndex(vec3(flooredPos.x+1, flooredPos.y, flooredPos.z));

  var corner_001 = convertVec3ToCloudTexIndex(vec3(flooredPos.x, flooredPos.y, flooredPos.z+1));
  var corner_101 = convertVec3ToCloudTexIndex(vec3(flooredPos.x+1, flooredPos.y, flooredPos.z+1));

  var corner_010 = convertVec3ToCloudTexIndex(vec3(flooredPos.x, flooredPos.y+1, flooredPos.z));
  var corner_110 = convertVec3ToCloudTexIndex(vec3(flooredPos.x+1, flooredPos.y+1, flooredPos.z));

  var corner_011 = convertVec3ToCloudTexIndex(vec3(flooredPos.x, flooredPos.y+1, flooredPos.z+1));
  var corner_111 = convertVec3ToCloudTexIndex(vec3(flooredPos.x+1, flooredPos.y+1, flooredPos.z+1));

  var x_lerp = factoredPos.x- floor(factoredPos.x);
  var interp_100 = mix((*lightText)[corner_000], (*lightText)[corner_100], x_lerp);
  var interp_101 = mix((*lightText)[corner_001], (*lightText)[corner_101], x_lerp);

  var interp_110 = mix((*lightText)[corner_010], (*lightText)[corner_110], x_lerp);
  var interp_111 = mix((*lightText)[corner_011], (*lightText)[corner_111], x_lerp);

  var y_lerp = factoredPos.y- floor(factoredPos.y);
  var interp_020 = mix(interp_100, interp_110, y_lerp);
  var interp_022 = mix(interp_101, interp_111, y_lerp);

  var z_lerp = factoredPos.z- floor(factoredPos.z);
  var final_interp = mix(interp_020, interp_022, z_lerp);


  return final_interp;
}

fn isInsideCloud(currPos: vec3f) -> f32 {
    let index = convertVec3ToCloudTexIndex(currPos);
    let noiseVal = trilinearInterpolatePosToTexture(currPos);
    //let noiseVal = cloudTextureSet.cloudTexture[convertVec3ToCloudTexIndexOriginal(currPos)];
    let maxY = 1.3;
    let maxX = 9.0;
    let noiseLimitAugmentY = 0.4 * (abs(currPos.y)/maxY)*(abs(currPos.y)/maxY);
    let noiseLimitAugmentX = 0.3 * (abs(currPos.x)/maxX)*(abs(currPos.x)/maxX);
    let noiseLimitAugmentZ = 0.3 * (abs(currPos.z)/maxX)*(abs(currPos.z)/maxX);
    var totalAugment = max(noiseLimitAugmentY, noiseLimitAugmentX);
    totalAugment = max(totalAugment, noiseLimitAugmentZ);
    if (currPos.y > -maxY && currPos.y < maxY ) {
      if(noiseVal > 0.4+totalAugment) {
        return noiseVal;
      }

      // var worley = WorleyNoise3D(currPos.xyz /1.0, 0.6);
      // var perlin = PerlinNoise(currPos.xyz /4.0);
      // var fbmVal = fbm3D(currPos.x, currPos.y, currPos.z);

      // if(fbm3D(currPos.x, currPos.y, currPos.z) > 0.5+noiseLimitAugmentY) {
      //   return 1.0;
      // }
      // if(PerlinNoise(currPos.xyz /4.0) > 0.3) {
      //   return true;
      // }
      // if(WorleyNoise3D(currPos.xyz /1.0, 0.6) < 0.5) {
      //   return true;
      // }

      // if((1.0 - worley)*perlin + perlin*fbmVal + fbmVal > 0.8) {
      //   return true;
      // }

    }
    return 0.0;
}

fn rayleigh_phaseFunction( theta : f32) -> f32 {
  return (3.0*(1.0+cos(theta)*cos(theta))) / 50.26548;
} 

// scattering and absorbtion 
fn rayleigh_sigma_scattering( pos : vec3f) -> vec3f {
  var density = exp((-1.0*pos.y)/8000.0);
  return vec3f(5.802, 13.558, 33.1)*0.000001*density;
} 

fn mie_phaseFunction( theta : f32, g : f32) -> f32 {
  return 0.11937 * ((1.0 - g*g)*(1.0+cos(theta)*cos(theta))) / ((2.0+g*g)*pow((1.0+g*g-2.0*g*cos(theta)), 1.5));
} 

// scattering and absorbtion 
fn mie_sigma_scattering( pos : vec3f) -> f32 {
  var density = exp((-1.0*pos.y)/1200.0);
  return density*(3.996);
} 

fn mie_sigma_absorption( pos : vec3f) -> f32 {
  var density = exp((-1.0*pos.y)/1200.0);
  return density*(4.40);
} 

fn atmosphere_T( xa : vec3f, xb : vec3f) -> f32 {
  var avgPos = (xa + xb) * 0.5;
  //var sigma_total = length(rayleigh_sigma_scattering(avgPos)) + mie_sigma_scattering(avgPos) + mie_sigma_absorption(avgPos);
  var sigma_total = mie_sigma_scattering(avgPos) + mie_sigma_absorption(avgPos);
  
  return exp(-1.0*sigma_total*0.0001*distance(xa, xb));
} 

fn atmosphere_S( x : vec3f, lightDir : vec3f) -> f32 {
  // TODO: add Visibility term and adjustable t_atmos
  return atmosphere_T(x, x + lightDir*1000.0);
} 


override editingPreview: u32 = 0u;

@fragment
fn main(in: FragInput) -> Output {

  let fragPosUV = vec2(in.fragPos.x/cameraUniforms.screenX, in.fragPos.y/cameraUniforms.screenY);

  var maxRayMarchDistance = 50.0;

  let lightPos = vec3(0.0, 25.0,0.0);

  let lightningPos = textureSample(lightningPositionTex, lightningPositionTexSampler, fragPosUV);
  let landPos = textureSample(landPositionTex, landPositionTexSampler, fragPosUV);
  let landNorm = textureSample(landColorTex, landColorTexSampler, fragPosUV);
  var objectColor = vec4f(0.0,0.0,0.0, 0.0); // lightning color
  var landColor = vec3f(0.0);
  var lightningDist = 9999.0;
  var landDist = 9999.0;
  if(lightningPos.a > 0.0) {
    lightningDist = distance(lightningPos.xyz, cameraUniforms.cameraPos.xyz);
    // we should do this later because now lightning bolts can be transparent. wanna keep raymarching for something opaque
    //maxRayMarchDistance = min(lightningDist, maxRayMarchDistance);
    objectColor = vec4f(1.0,0.8,1.0, 1.0);
  }
  if(landPos.a > 0.0) {
    landDist = distance(landPos.xyz, cameraUniforms.cameraPos.xyz);

    // moved the calc for the ground color below since we might need to combine the ground color with the bolt color
    //if (landDist < lightningDist) {
    //  objectColor = vec4f(0.1,0.21 + 0.2*fbm3D(landPos.x, landPos.y, landPos.z),0.18, 1.0);
    //}
    maxRayMarchDistance = min(landDist, maxRayMarchDistance);
  }
  let boltInFront = lightningPos.a > 0.0 && lightningDist <= landDist;
  let boltBrightness = lightningPos.a;
  if (boltInFront && boltBrightness >= 1.0) {
    maxRayMarchDistance = min(lightningDist, maxRayMarchDistance);
  } else if (landPos.a > 0.0) {
    let colorGradient = distance(lightPos, landPos.xyz)-25;
      //objectColor = vec4f(landNorm.xyz, 1.0);
      landColor = vec3f(0.1,0.3,0.3);
      let lambertian = abs(dot(landNorm.xyz, normalize(lightPos-landPos.xyz)));
      landColor = vec3f(0.3,0.3,0.3);
      landColor = landColor * (lambertian*0.5 + .5);
      //landColor = landNorm.xyz;
  }

  

  // adaptive ray marching variables
  var outside_cloud_stepFactor = 0.04;
  var inside_cloud_stepFactor = 0.02;
  if (editingPreview != 0u) {
    outside_cloud_stepFactor = 0.2;
    inside_cloud_stepFactor = 0.2;
  }

  let rayOrigin = cameraUniforms.cameraPos.xyz;
  let rayDir = normalize(in.vertPos.xyz - rayOrigin).xyz;

  var stepFactor = outside_cloud_stepFactor;
  var currMarchPos = rayOrigin + rayDir*0.001;

  var finalSkyColor = vec3(0.05,0.14,0.23);
  var accumulatedCloudColor = vec3(0.0);
  //finalSkyColor = vec3(0.0);

  // NEXT: IF ANGLE IS POINTING DOWN (Y < 0 ??) then show land color probably
  var l_i = normalize(lightPos);
  // should rayDir be negated ?????
  var tempRayDir = rayDir;
  if(rayDir.y < 0.0) {
    tempRayDir.y = -1.0 * tempRayDir.y;
  }
  var theta = acos(dot(l_i, 1.0*tempRayDir));
  // Mie
  // Rayleigh
  // Add them together
  var cameraPos = vec3f(0.0);
  var light_illuminance = vec3f(1.0, 1.0, 1.0);
  var currX = cameraPos;
  for(var i = 0; i < 15; i++) {
    currX += tempRayDir*1000.0;
    var l_scat_mie = mie_sigma_scattering(currX) * atmosphere_T(cameraPos, currX)*atmosphere_S(currX, l_i) * mie_phaseFunction(theta, 0.8)*light_illuminance;
    var l_scat_rayleigh = rayleigh_sigma_scattering(currX) * atmosphere_T(cameraPos, currX)*atmosphere_S(currX, l_i) * rayleigh_phaseFunction(theta)*light_illuminance;
    // ray march from origin to sky (only a few big steps) for all functions taking in x
    // NOTE: SIGMA GOES OUTSIDE SUMMATION for different lights
    //finalSkyColor += (l_scat_mie + l_scat_rayleigh) * 500.0;
    finalSkyColor += l_scat_mie*0.04 + l_scat_rayleigh*20000.0 + vec3f(mie_sigma_scattering(currX)*.004);
  }

  var occlusionFactor = 1.0;  // along primary ray
  var accumulatedDensity = 0.0; //used to early terminate ray at max density
  var capturedBoltForeground = false;
  var boltForegroundColor = vec3f(0.0);
  var boltForegroundDensity = 0.0;
  var dx = 2.9; // cloud density (uniform across cloud for now)
  var lg = inside_cloud_stepFactor;  // length of both primary and shadow ray step

  var css = vec3(0.9, 0.9, 0.9); // cloud base color

  // march along each ray untiwl max distance
  var currDistFromCamera = distance(currMarchPos, rayOrigin);
  while(currDistFromCamera < maxRayMarchDistance) {
    
    let primaryRayCloudSample = isInsideCloud(currMarchPos);
    // if outside cloud until this point and now inside cloud, switch to smaller step size
    // COMMENT OUT BELOW AND SET stepFactor TO inside_cloud_stepFactor TO REMOVE VARIABLE STEP SIZE
    if(primaryRayCloudSample > 0.0 && stepFactor > inside_cloud_stepFactor + 0.001) {
      currMarchPos -= rayDir*stepFactor;
      stepFactor = inside_cloud_stepFactor;
      continue;
    }
    // during the fade keep marching behind the bolt so the background fades in
    if (boltInFront && boltBrightness < 1.0 && !capturedBoltForeground &&
        distance(currMarchPos, rayOrigin) >= lightningDist) {
      boltForegroundColor = accumulatedCloudColor;
      boltForegroundDensity = accumulatedDensity;
      capturedBoltForeground = true;
    }
    if (primaryRayCloudSample > 0.0 && editingPreview != 0u) {
      // Editing uses the same density field with a fixed cloud color.
      let transmittance = exp(-dx * lg);
      accumulatedCloudColor += vec3f(0.44, 0.50, 0.59) * occlusionFactor * (1.0 - transmittance);
      occlusionFactor *= transmittance;
    } else if (primaryRayCloudSample > 0.0) {
      // TODO: For each light, do this iteration and add to clouds

      // basic lighting for "sun"
      occlusionFactor *= exp(-1.0 * dx *lg);
      // cast shadow ray
      var currMarchPos_ShadowRay = currMarchPos;
      var shadowRayDir = normalize(lightPos - currMarchPos);
      var txss = 0.0; // measure occlusion along shadow ray
      var dv = dot(rayDir, shadowRayDir); // dot between primary and shadow ray vectors
      // This is what will be stored in lighting grid
      var gridIndex = convertVec3ToCloudTexIndex(currMarchPos);
      
      
      // MULTI SCATTERING USING PRECOMPUTED GRID
      // let n = 3; // number of points to sample for multi scattering
      // var txms = 0.0001;
      // for(var k = 0; k < n; k++) {
      //   // calculate random point to sample
      //   var randomPoint = currMarchPos + (2.0 * random3(vec3(currMarchPos.x + f32(k), currMarchPos.y + f32(k), currMarchPos.z + f32(k))) - vec3(1.0, 1.0, 1.0));
      //   var txkss = trilinearInterpolatePosToLightTexture(randomPoint, 0);
      //   var avg_d = dx;
      //   if(isInsideCloud(randomPoint) <= 0.0) {
      //     avg_d = dx*0.5;
      //   }
      //   txms += distance(currMarchPos, randomPoint)*dx + txkss;
      // }
      // txss = txms;

      //SINGLE SCATTERING NAIVE BELOW
      // for(var j = 0; j < 10; j++) {
      //   var shadowRayCloudSample = isInsideCloud(currMarchPos_ShadowRay);
      //   if (shadowRayCloudSample > 0.0) {
      //     txss += dx *lg;
      //   }
      //   currMarchPos_ShadowRay += shadowRayDir*stepFactor;
      // }

      // SINGLE SCATTERING USING GRID
      var currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.cloudTexture);
      txss = currPosSSContribution;
      // DEBUG VIEW
      //txss = getLightPosDebug(currMarchPos, 0);
      //return Output(vec4f(vec3f(txss*1.0), 1.0), vec4f(vec3f(0.0), 1.0));
      
      var dp = 10.0 / txss;
      var L = 0.0795774 * dp * pow(0.5 + 0.5 * dv, dp); // 1/4pi * dp
      var s = 1.0;
      var lb = exp(-1.0*txss);
      var ixss = L + lb;
      

      // add to total color
      accumulatedCloudColor += occlusionFactor*css*ixss*(1.0-exp(-1.0 * dx *lg))*0.5;

      // was 2 but changes to 7 to see the contribution over the whole bolt better
      let lightingPointsArraySize: u32 = 5;

      // iterate through lightning (now the list of lighting bolts) point lights and add to cloud
      for (var boltIndex: u32 = 0; boltIndex < arrayLength(&lightningBoltList); boltIndex++) {
        // bolt is the record that will store the offsets for the other buffers we utilize
        let bolt = lightningBoltList[boltIndex];
        // don't have enough points to sample for the bolt
        if (bolt.pointCount < 2) {
          continue;
        }

        let timing = lightningTiming[bolt.timingIndex];
        let elapsed = lightningPlayback.time - timing.appearAt;
        // checks for valid timing and if the bolt should not be visible anymore (this is the last if statment)
        if (timing.ready == 0.0 || elapsed < 0.0 ||
            (lightningPlayback.stayVisible == 0.0 && elapsed >= timing.duration + lightningPlayback.disappearAfter)) {
          continue;
        }
        var lightBrightness = 1.0;
        if (lightningPlayback.stayVisible == 0.0 && lightningPlayback.disappearAfter > 0.0) {
          let timeLeft = timing.duration + lightningPlayback.disappearAfter - elapsed;
          lightBrightness = clamp(timeLeft / lightningPlayback.disappearAfter, 0.0, 1.0);
        }

        // getting the "percentage" of how much the bolt should be revealed
        var progress = 1.0;
        if (timing.duration > 0.0) {
          progress = min(1.0, elapsed / timing.duration);
        }
        // getting the depth of our lightning "tree" based on the ratio of how much should be revealed
        let revealDepth = u32(floor(timing.maximumDepth * progress + 0.000001));
        // shouldn't show anything at the beggining
        if (revealDepth == 0) {
          continue;
        }

        // getting the last revealed point. we check not just revealDepth because that grows overtime and can be more than the total number of points
        let tip = min(revealDepth, bolt.pointCount - 1);
        // in case the number of samples is greater than what our bolt current has, we will just sample all points along the bolt
        let sampleCount = min(lightingPointsArraySize, tip + 1);
        // get the samples we will actually need
        for (var sampleIndex: u32 = 0; sampleIndex < sampleCount; sampleIndex++) {
          let localIndex = sampleIndex * tip / max(1, sampleCount - 1);
          let pointIndex = bolt.pointOffset + localIndex;
          let currLightningNodePos = lightningPositions[pointIndex].xyz;

          currMarchPos_ShadowRay = currMarchPos;
          shadowRayDir = normalize(currLightningNodePos - currMarchPos);
          txss = 0.00001; // measure occlusion along shadow ray
          dv = dot(rayDir, shadowRayDir); // dot between primary and shadow ray vectors
          // This is what will be stored in lighting grid
          gridIndex = convertVec3ToCloudTexIndex(currMarchPos);


          //SINGLE SCATTERING NAIVE BELOW
          // for(var j = 0; j < 10; j++) {
          //   var shadowRayCloudSample = isInsideCloud(currMarchPos_ShadowRay);
          //   if (shadowRayCloudSample > 0.0) {
          //     txss += dx *lg;
          //   }
          //   currMarchPos_ShadowRay += shadowRayDir*stepFactor;
          // }

          // Precalculated lightning grid lighting
          let lightningGridIndex = boltIndex*sampleCount + sampleIndex;
          if(lightningGridIndex == 0) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture1);
          }
          else if(lightningGridIndex == 1) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture2);
          }
          else if(lightningGridIndex == 2) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture3);
          }
          else if(lightningGridIndex == 3) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture4);
          }
          else if(lightningGridIndex == 4) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture5);
          }
          else if(lightningGridIndex == 5) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture6);
          }
          else if(lightningGridIndex == 6) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture7);
          }
          else if(lightningGridIndex == 7) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture8);
          }
          else if(lightningGridIndex == 8) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture9);
          }
          else if(lightningGridIndex == 9) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture10);
          }
          else if(lightningGridIndex == 10) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture11);
          }
          else if(lightningGridIndex == 11) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture12);
          }
          else if(lightningGridIndex == 12) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture13);
          }
          else if(lightningGridIndex == 13) {
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture14);
          }
          else if(lightningGridIndex == 14){
            currPosSSContribution = trilinearInterpolatePosToLightTexture(currMarchPos, &lightGridTextureSet.lightningTexture15);
          }
          txss = currPosSSContribution;

          if(lightningGridIndex > 14) {
            for(var j = 0; j < 10; j++) {
              var shadowRayCloudSample = isInsideCloud(currMarchPos_ShadowRay);
              if (shadowRayCloudSample > 0.0) {
                txss += dx *lg;
              }
              currMarchPos_ShadowRay += shadowRayDir*stepFactor;
            }
          }

          dp = 10.0 / txss;
          L = 0.0795774 * dp * pow(0.5 + 0.5 * dv, dp); // 1/4pi * dp
          s = 1.0;
          lb = exp(-1.0*txss);
          ixss = L + lb;


          // add to total color 
          // just playing around with other colors. get rid of the last one if u want it just white
          accumulatedCloudColor += occlusionFactor*css*ixss*(1.0-exp(-1.0 * dx *lg))*0.05*lightBrightness *vec3f(1.0, 0.8, 1.0);
        }
      }


    }

    if (primaryRayCloudSample > 0.0) {
      // early ray termination if max density reached
      // COMMENT OUT BELOW TO REMOVE EARLY RAY TERMINATION
      accumulatedDensity += dx *lg;
      // if(accumulatedDensity > 7.0) {
      //   break;
      // }
    }

    currMarchPos += rayDir*stepFactor;
    currDistFromCamera = distance(currMarchPos, rayOrigin);
  }

  // occlude sky behind cloud instead of just adding to it
  let cloudOcclusionToSky = (1.0 - (accumulatedDensity/7.0));
  var background = finalSkyColor;
  if (landPos.a > 0.0) {
    background = landColor;
  }
  finalSkyColor =  background + accumulatedCloudColor;
  var bloomSource = vec3f(0.0);
  if (boltInFront) {
    let foreground = select(accumulatedCloudColor, boltForegroundColor, capturedBoltForeground);
    let density = select(accumulatedDensity, boltForegroundDensity, capturedBoltForeground);
    let boltVisibility = 1.0 - density / 3.0;
    let boltLight = objectColor.rgb * boltVisibility;
    finalSkyColor = mix(finalSkyColor, foreground + boltLight, vec3f(boltBrightness));
    bloomSource = max(boltLight, vec3f(0.0)) * boltBrightness;
  }

  return Output(vec4f(finalSkyColor.xyz, 1.0), vec4f(bloomSource, 1.0));
  
}
