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

struct LightningBoltPoints {
    count: u32,
    // vec4f alignment places the first point at byte 16.
    points: array<vec4f>,
};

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


@group(${bindGroup_uniforms}) @binding(0) var<storage, read_write> lightGridTextureSet: LightTextureSet;
@group(${bindGroup_uniforms}) @binding(1) var<uniform> time: f32;
@group(${bindGroup_uniforms}) @binding(2) var<storage, read> cloudTextureSet: CloudTextureSet;
@group(${bindGroup_uniforms}) @binding(3) var<storage, read> lightningBoltList: array<BoltOffset>;
@group(${bindGroup_uniforms}) @binding(4) var<storage, read> lightningTiming: array<BoltTiming>;
@group(${bindGroup_uniforms}) @binding(5) var<uniform> lightningPlayback: LightningPlayback;
@group(${bindGroup_uniforms}) @binding(6) var<storage, read> lightningPositions: array<vec4f>;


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

    }
    return 0.0;
}

@compute
@workgroup_size(${workgroupSize})
fn main(@builtin(global_invocation_id) globalIdx: vec3u) {
    let cloudTexElementIdx = globalIdx.x;
    if (cloudTexElementIdx >= lightGridTextureSet.numElements) {
        return;
    }

    let scaledTime = time / 5000.f;

    let x = cloudTexElementIdx % lightGridTextureSet.rowSize;
    let y = floor(f32((cloudTexElementIdx/lightGridTextureSet.rowSize)% lightGridTextureSet.rowSizeY));
    let z = floor(f32(cloudTexElementIdx/(lightGridTextureSet.rowSize*lightGridTextureSet.rowSizeY)));
    let position = vec3(f32(x),f32(y),f32(z));

    // XYZ that raycaster will be using
    var halfRow = 0.5*f32(lightGridTextureSet.rowSize);
    var halfRowY = 0.5*f32(lightGridTextureSet.rowSizeY);
    var possibleNegativePos = vec3(position.x - halfRow, position.y - halfRowY, position.z - halfRow);
    // divisor below needs to match pos* value!
    var unfactoredPos = possibleNegativePos / 34.0;


    // BELOW VARS NEED TO MATCH  VOLUMETRIC EXACTLY
    var lightningPointsArray = array<vec3f, 2>();
    var lightningPointsArraySize = 2;
    lightningPointsArray[0] = vec3(0.0,5.0,0.0);
    lightningPointsArray[1] = vec3(0.0,-5.0,0.0);

    var outside_cloud_stepFactor = 0.04;
    var inside_cloud_stepFactor = 0.02;

    let lightPos = vec3(0.0,25.0,0.0);

    var occlusionFactor = 1.0;  // along primary ray
    var accumulatedDensity = 0.0; //used to early terminate ray at max density
    var dx = 4.9; // cloud density (uniform across cloud for now)
    var lg = inside_cloud_stepFactor;  // length of both primary and shadow ray step

    var currMarchPos_ShadowRay = unfactoredPos;
    var shadowRayDir = normalize(lightPos - currMarchPos_ShadowRay);
    var txss = 0.00001; // measure occlusion along shadow ray, make very small value to avoid dividing by 0.0
    // for multi scattering, create shadow rays starting at N different points
    for(var j = 0; j < 17; j++) {
      let shadowRayCloudSample = isInsideCloud(currMarchPos_ShadowRay);
      if (shadowRayCloudSample > 0.0) {
        txss += dx *lg;
      }
      currMarchPos_ShadowRay += shadowRayDir*inside_cloud_stepFactor;
    }

    lightGridTextureSet.cloudTexture[cloudTexElementIdx] = txss;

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
      var lightBrightness = 0.5;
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

        currMarchPos_ShadowRay = unfactoredPos;
        shadowRayDir = normalize(currLightningNodePos - unfactoredPos);
        txss = 0.00001; // measure occlusion along shadow ray
        //dv = dot(rayDir, shadowRayDir); // dot between primary and shadow ray vectors
        // This is what will be stored in lighting grid
        var gridIndex = convertVec3ToCloudTexIndex(unfactoredPos);
        //currPosSSContribution = trilinearInterpolatePosToLightTexture(unfactoredPos, 0);


        //SINGLE SCATTERING NAIVE BELOW
        for(var j = 0; j < 10; j++) {
          var shadowRayCloudSample = isInsideCloud(currMarchPos_ShadowRay);
          if (shadowRayCloudSample > 0.0) {
            // UNCOMMENT TO GET BACK LIGHTNING
            txss += dx *lg;
          }
          currMarchPos_ShadowRay += shadowRayDir*inside_cloud_stepFactor;
        }

        // dp = 10.0 / txss;
        // L = 0.0795774 * dp * pow(0.5 + 0.5 * dv, dp); // 1/4pi * dp
        // s = 1.0;
        // lb = exp(-1.0*txss);
        // ixss = L + lb;


        // add to total color 
        // just playing around with other colors. get rid of the last one if u want it just white
        //accumulatedCloudColor += occlusionFactor*css*ixss*(1.0-exp(-1.0 * dx *lg))*0.05*lightBrightness *vec3f(1.0, 0.8, 1.0);
        let lightningGridIndex = boltIndex*sampleCount + sampleIndex;

        if(lightningGridIndex == 0) {
          lightGridTextureSet.lightningTexture1[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 1) {
          lightGridTextureSet.lightningTexture2[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 2) {
          lightGridTextureSet.lightningTexture3[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 3) {
          lightGridTextureSet.lightningTexture4[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 4) {
          lightGridTextureSet.lightningTexture5[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 5) {
          lightGridTextureSet.lightningTexture6[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 6) {
          lightGridTextureSet.lightningTexture7[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 7) {
          lightGridTextureSet.lightningTexture8[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 8) {
          lightGridTextureSet.lightningTexture9[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 9) {
          lightGridTextureSet.lightningTexture10[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 10) {
          lightGridTextureSet.lightningTexture11[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 11) {
          lightGridTextureSet.lightningTexture12[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 12) {
          lightGridTextureSet.lightningTexture13[cloudTexElementIdx] = txss;
        }
        else if(lightningGridIndex == 14) {
          lightGridTextureSet.lightningTexture14[cloudTexElementIdx] = txss;
        }
        else {
          lightGridTextureSet.lightningTexture15[cloudTexElementIdx] = txss;
        }
      }
    }

}
