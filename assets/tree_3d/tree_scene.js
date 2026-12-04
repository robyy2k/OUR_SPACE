(function () {
  'use strict';

  if (typeof THREE === 'undefined') {
    return;
  }

  var canvas = document.getElementById('tree-canvas');
  if (!canvas) {
    return;
  }

  var renderer = new THREE.WebGLRenderer({
    canvas: canvas,
    antialias: true,
    powerPreference: 'high-performance',
    alpha: false
  });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.setSize(window.innerWidth, window.innerHeight, false);
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  if (THREE.SRGBColorSpace) {
    renderer.outputColorSpace = THREE.SRGBColorSpace;
  }
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.08;

  var scene = new THREE.Scene();
  scene.background = new THREE.Color(0x0c1733);
  scene.fog = new THREE.FogExp2(0x0c1733, 0.022);

  var camera = new THREE.PerspectiveCamera(
    42,
    Math.max(window.innerWidth, 1) / Math.max(window.innerHeight, 1),
    0.1,
    120
  );

  // Camera orbit state
  var DEFAULT_ORBIT = {
    theta: 0.35,
    phi: 1.08,
    radius: 6.9,
    targetY: 1.55
  };
  var orbit = {
    theta: DEFAULT_ORBIT.theta,
    phi: DEFAULT_ORBIT.phi,
    radius: DEFAULT_ORBIT.radius,
    targetRadius: DEFAULT_ORBIT.radius,
    velTheta: 0,
    velPhi: 0,
    targetY: DEFAULT_ORBIT.targetY
  };

  function updateCameraPosition() {
    var sinPhi = Math.sin(orbit.phi);
    var cosPhi = Math.cos(orbit.phi);
    camera.position.set(
      orbit.radius * sinPhi * Math.sin(orbit.theta),
      orbit.targetY + orbit.radius * cosPhi,
      orbit.radius * sinPhi * Math.cos(orbit.theta)
    );
    camera.lookAt(0, orbit.targetY, 0);
  }
  updateCameraPosition();

  window.resetTreeCamera = function () {
    orbit.theta = DEFAULT_ORBIT.theta;
    orbit.phi = DEFAULT_ORBIT.phi;
    orbit.targetRadius = DEFAULT_ORBIT.radius;
    orbit.radius = DEFAULT_ORBIT.radius;
    orbit.velTheta = 0;
    orbit.velPhi = 0;
  };

  // Lighting
  var hemiLight = new THREE.HemisphereLight(0xcbe5ff, 0x26324d, 0.85);
  scene.add(hemiLight);

  var dirLight = new THREE.DirectionalLight(0xfff1d6, 1.35);
  dirLight.position.set(4.5, 8.5, 5.0);
  dirLight.castShadow = true;
  dirLight.shadow.mapSize.width = 1024;
  dirLight.shadow.mapSize.height = 1024;
  dirLight.shadow.camera.near = 1.0;
  dirLight.shadow.camera.far = 22.0;
  var d = 4.5;
  dirLight.shadow.camera.left = -d;
  dirLight.shadow.camera.right = d;
  dirLight.shadow.camera.top = d;
  dirLight.shadow.camera.bottom = -d;
  dirLight.shadow.bias = -0.0005;
  scene.add(dirLight);

  var rimLight = new THREE.DirectionalLight(0x7fb4ff, 0.48);
  rimLight.position.set(-5.0, 4.0, -4.5);
  scene.add(rimLight);

  var accentPointLight = new THREE.PointLight(0xffd77a, 0.7, 10);
  accentPointLight.position.set(0, 3.2, 0.5);
  scene.add(accentPointLight);

  // Root groups for clean rebuilds
  var worldGroup = new THREE.Group();
  scene.add(worldGroup);

  var skyGroup = new THREE.Group();
  var groundGroup = new THREE.Group();
  var treeGroup = new THREE.Group();
  var canopySwayGroup = new THREE.Group();
  var topGroup = new THREE.Group();
  var ornamentGroup = new THREE.Group();
  var companionGroup = new THREE.Group();
  var fxGroup = new THREE.Group();

  worldGroup.add(skyGroup);
  worldGroup.add(groundGroup);
  worldGroup.add(treeGroup);
  treeGroup.add(canopySwayGroup);
  canopySwayGroup.add(topGroup);
  canopySwayGroup.add(ornamentGroup);
  worldGroup.add(companionGroup);
  worldGroup.add(fxGroup);

  // Dynamic animation registries
  var animatedItems = {
    twinkleLights: [],
    swingingItems: [],
    orbitingButterflies: [],
    floatingMotes: [],
    fallingParticles: [],
    shootingStars: [],
    auroraMeshes: [],
    rotatingTops: [],
    tapSparkles: null,
    tapBurstTime: -10,
    swayImpulse: 0
  };

  function disposeGroup(group) {
    while (group.children.length > 0) {
      var child = group.children[0];
      group.remove(child);
      if (child.children && child.children.length > 0) {
        disposeGroup(child);
      }
      if (child.geometry) {
        child.geometry.dispose();
      }
      if (child.material) {
        if (Array.isArray(child.material)) {
          child.material.forEach(function (m) {
            if (m.map) m.map.dispose();
            m.dispose();
          });
        } else {
          if (child.material.map) child.material.map.dispose();
          child.material.dispose();
        }
      }
    }
  }

  function clearSceneLayers() {
    disposeGroup(skyGroup);
    disposeGroup(groundGroup);
    disposeGroup(canopySwayGroup);
    // Re-attach topGroup & ornamentGroup inside canopySwayGroup
    canopySwayGroup.add(topGroup);
    canopySwayGroup.add(ornamentGroup);
    // Remove trunk/roots directly in treeGroup except canopySwayGroup
    for (var i = treeGroup.children.length - 1; i >= 0; i--) {
      if (treeGroup.children[i] !== canopySwayGroup) {
        var c = treeGroup.children[i];
        treeGroup.remove(c);
        if (c.geometry) c.geometry.dispose();
        if (c.material) c.material.dispose();
      }
    }
    disposeGroup(topGroup);
    disposeGroup(ornamentGroup);
    disposeGroup(companionGroup);
    disposeGroup(fxGroup);

    animatedItems.twinkleLights = [];
    animatedItems.swingingItems = [];
    animatedItems.orbitingButterflies = [];
    animatedItems.floatingMotes = [];
    animatedItems.fallingParticles = [];
    animatedItems.shootingStars = [];
    animatedItems.auroraMeshes = [];
    animatedItems.rotatingTops = [];
    animatedItems.tapSparkles = null;
  }

  // Helpers
  function makeMat(opts) {
    return new THREE.MeshStandardMaterial(opts);
  }

  function hasItem(set, id) {
    return !!set[id];
  }

  function findFirstMatch(set, prefix, fallback) {
    var keys = Object.keys(set);
    for (var i = 0; i < keys.length; i++) {
      if (keys[i].indexOf(prefix) === 0 && set[keys[i]]) {
        return keys[i];
      }
    }
    return fallback;
  }

  // Sky Dome Gradient Shader
  function buildSkyDome(topHex, midHex, botHex) {
    var skyGeo = new THREE.SphereGeometry(38, 32, 20);
    var skyMat = new THREE.ShaderMaterial({
      side: THREE.BackSide,
      depthWrite: false,
      uniforms: {
        topColor: { value: new THREE.Color(topHex) },
        midColor: { value: new THREE.Color(midHex) },
        bottomColor: { value: new THREE.Color(botHex) }
      },
      vertexShader: [
        'varying vec3 vWorldPos;',
        'void main() {',
        '  vec4 wp = modelMatrix * vec4(position, 1.0);',
        '  vWorldPos = wp.xyz;',
        '  gl_Position = projectionMatrix * viewMatrix * wp;',
        '}'
      ].join('\n'),
      fragmentShader: [
        'uniform vec3 topColor;',
        'uniform vec3 midColor;',
        'uniform vec3 bottomColor;',
        'varying vec3 vWorldPos;',
        'void main() {',
        '  float h = normalize(vWorldPos).y;',
        '  vec3 col = mix(bottomColor, midColor, smoothstep(-0.25, 0.22, h));',
        '  col = mix(col, topColor, smoothstep(0.18, 0.85, h));',
        '  gl_FragColor = vec4(col, 1.0);',
        '}'
      ].join('\n')
    });
    var mesh = new THREE.Mesh(skyGeo, skyMat);
    skyGroup.add(mesh);
    scene.background = new THREE.Color(midHex);
    scene.fog.color = new THREE.Color(midHex);
  }

  function addStarfield(count, colorHex, size) {
    var positions = new Float32Array(count * 3);
    for (var i = 0; i < count; i++) {
      var u = Math.random();
      var v = Math.random();
      var theta = 2 * Math.PI * u;
      var phi = Math.acos(2 * v - 1) * 0.55;
      var r = 24 + Math.random() * 8;
      positions[i * 3] = r * Math.sin(phi) * Math.cos(theta);
      positions[i * 3 + 1] = Math.abs(r * Math.cos(phi)) + 1.5;
      positions[i * 3 + 2] = r * Math.sin(phi) * Math.sin(theta);
    }
    var geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
    var mat = new THREE.PointsMaterial({
      color: colorHex,
      size: size || 0.16,
      transparent: true,
      opacity: 0.9
    });
    skyGroup.add(new THREE.Points(geo, mat));
  }

  function buildSkyLayer(skyId, equippedSet) {
    // Configure lighting & sky per skyId
    if (skyId === 'sky_serene_morning') {
      buildSkyDome(0x4f95ff, 0x8ec5fc, 0xffe2c7);
      hemiLight.color.setHex(0xeaf4ff);
      hemiLight.groundColor.setHex(0x4b5c49);
      hemiLight.intensity = 1.05;
      dirLight.color.setHex(0xfff5e0);
      dirLight.intensity = 1.45;
      var sun = new THREE.Mesh(
        new THREE.SphereGeometry(0.95, 24, 24),
        new THREE.MeshBasicMaterial({ color: 0xffe596 })
      );
      sun.position.set(8, 10, -14);
      skyGroup.add(sun);
      // Soft clouds
      var cloudMat = makeMat({ color: 0xffffff, roughness: 0.9, metalness: 0.0 });
      for (var c = 0; c < 4; c++) {
        var cg = new THREE.Group();
        for (var p = 0; p < 3; p++) {
          var puff = new THREE.Mesh(new THREE.SphereGeometry(0.55 - p * 0.08, 12, 12), cloudMat);
          puff.position.set((p - 1) * 0.48, (p % 2) * 0.15, 0);
          puff.scale.set(1.3, 0.75, 0.85);
          cg.add(puff);
        }
        cg.position.set(-8 + c * 5.4, 7.5 + (c % 2) * 1.2, -13 - (c % 2) * 2);
        skyGroup.add(cg);
      }
    } else if (skyId === 'sky_golden_afternoon') {
      buildSkyDome(0x3f6ec9, 0xff9f68, 0xffd27f);
      hemiLight.color.setHex(0xffe1b8);
      hemiLight.groundColor.setHex(0x523729);
      hemiLight.intensity = 0.98;
      dirLight.color.setHex(0xffc978);
      dirLight.intensity = 1.55;
      var gSun = new THREE.Mesh(
        new THREE.SphereGeometry(1.15, 24, 24),
        new THREE.MeshBasicMaterial({ color: 0xffd269 })
      );
      gSun.position.set(-7, 6.2, -15);
      skyGroup.add(gSun);
    } else if (skyId === 'sky_beach_sunset') {
      buildSkyDome(0x28215c, 0xc84b7a, 0xff9d5c);
      hemiLight.color.setHex(0xffb5d1);
      hemiLight.groundColor.setHex(0x3a2645);
      hemiLight.intensity = 0.92;
      dirLight.color.setHex(0xff8e63);
      dirLight.intensity = 1.4;
      var sSun = new THREE.Mesh(
        new THREE.SphereGeometry(1.3, 24, 24),
        new THREE.MeshBasicMaterial({ color: 0xff6b5b })
      );
      sSun.position.set(0, 3.6, -16);
      skyGroup.add(sSun);
    } else if (skyId === 'sky_full_moon') {
      buildSkyDome(0x070d1f, 0x132247, 0x243b6b);
      hemiLight.color.setHex(0x9ec0ff);
      hemiLight.groundColor.setHex(0x162036);
      hemiLight.intensity = 0.82;
      dirLight.color.setHex(0xd6e6ff);
      dirLight.intensity = 1.18;
      addStarfield(180, 0xffffff, 0.14);
      var moon = new THREE.Mesh(
        new THREE.SphereGeometry(1.05, 24, 24),
        new THREE.MeshBasicMaterial({ color: 0xfff6d1 })
      );
      moon.position.set(6.5, 8.8, -14);
      skyGroup.add(moon);
    } else if (skyId === 'sky_meteor_shower') {
      buildSkyDome(0x050816, 0x0f1a3a, 0x1c2f5c);
      hemiLight.color.setHex(0xa8c7ff);
      hemiLight.groundColor.setHex(0x13192b);
      hemiLight.intensity = 0.8;
      dirLight.color.setHex(0xcbe0ff);
      dirLight.intensity = 1.15;
      addStarfield(230, 0xe8f2ff, 0.16);
      for (var m = 0; m < 5; m++) {
        var mGeo = new THREE.CylinderGeometry(0.015, 0.05, 1.3, 6);
        mGeo.rotateZ(Math.PI * 0.35);
        var mMesh = new THREE.Mesh(
          mGeo,
          new THREE.MeshBasicMaterial({ color: 0xffe49e, transparent: true, opacity: 0.9 })
        );
        mMesh.position.set(-10 + m * 4.5, 8 + (m % 3) * 1.4, -10 - m);
        mMesh.userData = { speed: 0.08 + m * 0.02, offset: m * 1.3 };
        skyGroup.add(mMesh);
        animatedItems.shootingStars.push(mMesh);
      }
    } else if (skyId === 'sky_aurora_boreal') {
      buildSkyDome(0x03111c, 0x092b3b, 0x11474d);
      hemiLight.color.setHex(0x7effd4);
      hemiLight.groundColor.setHex(0x102833);
      hemiLight.intensity = 0.9;
      dirLight.color.setHex(0xb8fff0);
      dirLight.intensity = 1.15;
      addStarfield(180, 0xd8fff5, 0.14);
      var auroraColors = [0x3ef2b2, 0x45caff, 0xa864ff];
      for (var a = 0; a < 3; a++) {
        var aGeo = new THREE.PlaneGeometry(18, 3.2, 24, 4);
        var aMat = new THREE.MeshBasicMaterial({
          color: auroraColors[a],
          transparent: true,
          opacity: 0.28,
          side: THREE.DoubleSide,
          depthWrite: false
        });
        var aMesh = new THREE.Mesh(aGeo, aMat);
        aMesh.position.set((a - 1) * 2.2, 7.6 + a * 0.7, -11 - a * 1.2);
        aMesh.rotation.x = 0.25;
        aMesh.userData = { phase: a * 1.6, basePositions: aGeo.attributes.position.array.slice() };
        skyGroup.add(aMesh);
        animatedItems.auroraMeshes.push(aMesh);
      }
    } else if (skyId === 'sky_galaxy_nebula') {
      buildSkyDome(0x090418, 0x26104a, 0x4b185c);
      hemiLight.color.setHex(0xe3b8ff);
      hemiLight.groundColor.setHex(0x1b0d30);
      hemiLight.intensity = 0.88;
      dirLight.color.setHex(0xf2d1ff);
      dirLight.intensity = 1.2;
      addStarfield(280, 0xffe6ff, 0.17);
      addStarfield(120, 0x7be0ff, 0.2);
      var nebRing = new THREE.Mesh(
        new THREE.TorusGeometry(9.5, 1.1, 10, 40),
        new THREE.MeshBasicMaterial({
          color: 0xd966ff,
          transparent: true,
          opacity: 0.16,
          depthWrite: false
        })
      );
      nebRing.position.set(0, 8.5, -14);
      nebRing.rotation.set(0.95, 0.4, 0.35);
      skyGroup.add(nebRing);
    } else if (skyId === 'sky_xmas_village') {
      buildSkyDome(0x071329, 0x122b4d, 0x284d78);
      hemiLight.color.setHex(0xcbe2ff);
      hemiLight.groundColor.setHex(0x1a2840);
      hemiLight.intensity = 0.88;
      dirLight.color.setHex(0xffe9c9);
      dirLight.intensity = 1.22;
      addStarfield(160, 0xffffff, 0.14);
      // Distant illuminated village cottages
      var houseMat = makeMat({ color: 0x3b2c35, roughness: 0.8 });
      var roofMat = makeMat({ color: 0xf4f8ff, roughness: 0.9 });
      var winMat = new THREE.MeshBasicMaterial({ color: 0xffd166 });
      for (var h = 0; h < 6; h++) {
        var ang = (h / 6) * Math.PI * 2 + 0.4;
        var dist = 7.6 + (h % 2) * 1.4;
        var hx = Math.cos(ang) * dist;
        var hz = Math.sin(ang) * dist;
        var cottage = new THREE.Group();
        var body = new THREE.Mesh(new THREE.BoxGeometry(0.75, 0.55, 0.75), houseMat);
        body.position.y = 0.27;
        var roof = new THREE.Mesh(new THREE.ConeGeometry(0.65, 0.48, 4), roofMat);
        roof.position.y = 0.76;
        roof.rotation.y = Math.PI * 0.25;
        var win = new THREE.Mesh(new THREE.PlaneGeometry(0.22, 0.22), winMat);
        win.position.set(0, 0.28, 0.38);
        cottage.add(body, roof, win);
        cottage.position.set(hx, -0.35, hz);
        cottage.lookAt(0, -0.35, 0);
        skyGroup.add(cottage);
      }
    } else {
      // sky_couple_golden_aura or fallback
      buildSkyDome(0x1b1236, 0x5c2d5e, 0xd48c46);
      hemiLight.color.setHex(0xffe6b3);
      hemiLight.groundColor.setHex(0x3b242e);
      hemiLight.intensity = 0.96;
      dirLight.color.setHex(0xffd478);
      dirLight.intensity = 1.45;
      addStarfield(140, 0xffe7a8, 0.15);
    }

    // Extra golden aura ring when sky_couple_golden_aura is active
    if (hasItem(equippedSet, 'sky_couple_golden_aura')) {
      var auraHalo = new THREE.Mesh(
        new THREE.TorusGeometry(2.55, 0.055, 12, 48),
        new THREE.MeshBasicMaterial({ color: 0xffd970, transparent: true, opacity: 0.78 })
      );
      auraHalo.rotation.x = Math.PI * 0.5;
      auraHalo.position.y = 0.25;
      fxGroup.add(auraHalo);
      animatedItems.rotatingTops.push(auraHalo);
    }
  }

  // Base & Ground Layer (9 items)
  function buildGroundLayer(groundId) {
    var baseY = 0;
    if (groundId === 'ground_terracotta') {
      var pot = new THREE.Mesh(
        new THREE.CylinderGeometry(1.18, 0.85, 0.92, 24),
        makeMat({ color: 0xc96444, roughness: 0.75, metalness: 0.06 })
      );
      pot.position.y = -0.46;
      pot.castShadow = true;
      pot.receiveShadow = true;
      var rim = new THREE.Mesh(
        new THREE.TorusGeometry(1.18, 0.09, 10, 28),
        makeMat({ color: 0xb85335, roughness: 0.7 })
      );
      rim.rotation.x = Math.PI * 0.5;
      rim.position.y = 0.0;
      var soil = new THREE.Mesh(
        new THREE.CylinderGeometry(1.1, 1.1, 0.1, 24),
        makeMat({ color: 0x4b3324, roughness: 0.95 })
      );
      soil.position.y = -0.02;
      soil.receiveShadow = true;
      groundGroup.add(pot, rim, soil);
    } else if (groundId === 'ground_royal_ceramic') {
      var gPot = new THREE.Mesh(
        new THREE.CylinderGeometry(1.22, 0.88, 0.95, 28),
        makeMat({ color: 0xf4c861, roughness: 0.22, metalness: 0.82 })
      );
      gPot.position.y = -0.47;
      gPot.castShadow = true;
      gPot.receiveShadow = true;
      var gRim = new THREE.Mesh(
        new THREE.TorusGeometry(1.22, 0.08, 12, 32),
        makeMat({ color: 0xffe494, roughness: 0.15, metalness: 0.9 })
      );
      gRim.rotation.x = Math.PI * 0.5;
      var gSoil = new THREE.Mesh(
        new THREE.CylinderGeometry(1.14, 1.14, 0.09, 28),
        makeMat({ color: 0x3b2618, roughness: 0.95 })
      );
      gSoil.position.y = -0.02;
      gSoil.receiveShadow = true;
      groundGroup.add(gPot, gRim, gSoil);
    } else if (groundId === 'ground_flower_lawn') {
      var hill = new THREE.Mesh(
        new THREE.SphereGeometry(2.4, 28, 16, 0, Math.PI * 2, 0, Math.PI * 0.36),
        makeMat({ color: 0x4aa858, roughness: 0.88 })
      );
      hill.position.y = -1.65;
      hill.receiveShadow = true;
      groundGroup.add(hill);
      var fColors = [0xff7eb6, 0xffe066, 0x7ecbff, 0xffffff];
      for (var f = 0; f < 18; f++) {
        var ang = (f / 18) * Math.PI * 2 + (f % 3) * 0.2;
        var rad = 0.85 + (f % 4) * 0.32;
        var fl = new THREE.Mesh(
          new THREE.DodecahedronGeometry(0.085, 0),
          makeMat({ color: fColors[f % fColors.length], roughness: 0.5 })
        );
        fl.position.set(Math.cos(ang) * rad, 0.02 - rad * 0.04, Math.sin(ang) * rad);
        groundGroup.add(fl);
      }
    } else if (groundId === 'ground_xmas_snow') {
      var snowHill = new THREE.Mesh(
        new THREE.SphereGeometry(2.55, 28, 16, 0, Math.PI * 2, 0, Math.PI * 0.35),
        makeMat({ color: 0xf0f6ff, roughness: 0.65, metalness: 0.05 })
      );
      snowHill.position.y = -1.8;
      snowHill.receiveShadow = true;
      groundGroup.add(snowHill);
    } else if (groundId === 'ground_zen_garden') {
      var sand = new THREE.Mesh(
        new THREE.CylinderGeometry(2.25, 2.35, 0.28, 32),
        makeMat({ color: 0xe8dcc4, roughness: 0.92 })
      );
      sand.position.y = -0.14;
      sand.receiveShadow = true;
      groundGroup.add(sand);
      // Raked concentric rings
      for (var r = 0; r < 3; r++) {
        var ring = new THREE.Mesh(
          new THREE.TorusGeometry(0.9 + r * 0.42, 0.025, 6, 36),
          makeMat({ color: 0xd4c3a3, roughness: 0.95 })
        );
        ring.rotation.x = Math.PI * 0.5;
        ring.position.y = 0.01;
        groundGroup.add(ring);
      }
      var stoneMat = makeMat({ color: 0x495057, roughness: 0.6, metalness: 0.1 });
      var s1 = new THREE.Mesh(new THREE.DodecahedronGeometry(0.24, 1), stoneMat);
      s1.scale.set(1.2, 0.65, 1.0);
      s1.position.set(1.1, 0.08, 0.7);
      var s2 = new THREE.Mesh(new THREE.DodecahedronGeometry(0.16, 1), stoneMat);
      s2.scale.set(1.1, 0.6, 0.9);
      s2.position.set(-1.15, 0.06, -0.5);
      groundGroup.add(s1, s2);
    } else if (groundId === 'ground_marble_pedestal') {
      var ped = new THREE.Mesh(
        new THREE.CylinderGeometry(1.42, 1.65, 0.62, 8),
        makeMat({ color: 0xd8f0ff, roughness: 0.14, metalness: 0.18, transparent: true, opacity: 0.9 })
      );
      ped.position.y = -0.31;
      ped.receiveShadow = true;
      var pedTop = new THREE.Mesh(
        new THREE.CylinderGeometry(1.48, 1.48, 0.08, 8),
        makeMat({ color: 0xffffff, roughness: 0.12, metalness: 0.25 })
      );
      pedTop.position.y = 0.0;
      pedTop.receiveShadow = true;
      groundGroup.add(ped, pedTop);
    } else if (groundId === 'ground_mirrored_lake') {
      var lake = new THREE.Mesh(
        new THREE.CylinderGeometry(2.75, 2.75, 0.1, 36),
        makeMat({ color: 0x3b8eea, roughness: 0.08, metalness: 0.85 })
      );
      lake.position.y = -0.14;
      lake.receiveShadow = true;
      var islet = new THREE.Mesh(
        new THREE.CylinderGeometry(1.15, 1.32, 0.22, 24),
        makeMat({ color: 0x4ca860, roughness: 0.85 })
      );
      islet.position.y = -0.06;
      islet.receiveShadow = true;
      groundGroup.add(lake, islet);
    } else {
      // ground_floating_island
      var topDisk = new THREE.Mesh(
        new THREE.CylinderGeometry(1.95, 1.65, 0.36, 14),
        makeMat({ color: 0x4ca662, roughness: 0.85 })
      );
      topDisk.position.y = -0.16;
      topDisk.receiveShadow = true;
      var rockCone = new THREE.Mesh(
        new THREE.ConeGeometry(1.62, 1.45, 9),
        makeMat({ color: 0x6b5b53, roughness: 0.92 })
      );
      rockCone.rotation.x = Math.PI;
      rockCone.position.y = -1.04;
      groundGroup.add(topDisk, rockCone);
      // Suspended mini rocks
      for (var k = 0; k < 4; k++) {
        var ka = (k / 4) * Math.PI * 2 + 0.5;
        var mr = new THREE.Mesh(
          new THREE.DodecahedronGeometry(0.18, 0),
          makeMat({ color: 0x7c6a60, roughness: 0.9 })
        );
        mr.position.set(Math.cos(ka) * 1.95, -0.75 - (k % 2) * 0.25, Math.sin(ka) * 1.95);
        groundGroup.add(mr);
      }
    }
    return baseY;
  }

  // Trunk + 4 Growth Stages + 8 Tree Species
  function buildTreeAndCanopy(level, speciesId, equippedSet) {
    var lvl = Math.max(1, Math.min(4, level || 1));
    var trunkScale = [0, 0.72, 0.88, 1.04, 1.18][lvl];
    var trunkHeight = [0, 1.95, 2.32, 2.65, 2.95][lvl];

    var isCrystal = speciesId === 'species_crystal_mystic';
    var isGolden = speciesId === 'species_golden_eternity';
    var isPine = speciesId === 'species_xmas_pine' || speciesId === 'species_snow_pine';

    var trunkMat = isCrystal
      ? makeMat({ color: 0x99d9ff, roughness: 0.15, metalness: 0.25, transparent: true, opacity: 0.85, emissive: 0x194d80, emissiveIntensity: 0.35 })
      : isGolden
        ? makeMat({ color: 0xd9a441, roughness: 0.28, metalness: 0.82 })
        : makeMat({ color: 0x6b452b, roughness: 0.9, metalness: 0.02 });

    var trunkGeo = new THREE.CylinderGeometry(
      0.16 * trunkScale,
      0.32 * trunkScale,
      trunkHeight,
      14
    );
    var trunk = new THREE.Mesh(trunkGeo, trunkMat);
    trunk.position.y = trunkHeight * 0.5;
    trunk.castShadow = true;
    trunk.receiveShadow = true;
    treeGroup.add(trunk);

    // Level 2+ visible roots
    if (lvl >= 2) {
      for (var r = 0; r < 4; r++) {
        var ra = (r / 4) * Math.PI * 2 + 0.3;
        var root = new THREE.Mesh(
          new THREE.CylinderGeometry(0.05 * trunkScale, 0.12 * trunkScale, 0.55, 8),
          trunkMat
        );
        root.position.set(Math.cos(ra) * 0.25 * trunkScale, 0.14, Math.sin(ra) * 0.25 * trunkScale);
        root.rotation.z = -Math.cos(ra) * 0.65;
        root.rotation.x = Math.sin(ra) * 0.65;
        treeGroup.add(root);
      }
    }

    // Level 3+ secondary branches & glowing base ring
    if (lvl >= 3 && !isPine) {
      for (var b = 0; b < 3; b++) {
        var ba = (b / 3) * Math.PI * 2 + 0.7;
        var br = new THREE.Mesh(
          new THREE.CylinderGeometry(0.05, 0.09, 0.95, 8),
          trunkMat
        );
        br.position.set(Math.cos(ba) * 0.32, trunkHeight * 0.65, Math.sin(ba) * 0.32);
        br.rotation.z = -Math.cos(ba) * 0.7;
        br.rotation.x = Math.sin(ba) * 0.7;
        treeGroup.add(br);
      }
      var lvlRing = new THREE.Mesh(
        new THREE.TorusGeometry(0.62, 0.028, 8, 32),
        new THREE.MeshBasicMaterial({ color: 0x76b7ff, transparent: true, opacity: 0.7 })
      );
      lvlRing.rotation.x = Math.PI * 0.5;
      lvlRing.position.y = 0.06;
      fxGroup.add(lvlRing);
    }

    // Level 4 orbital golden particles
    if (lvl >= 4) {
      for (var o = 0; o < 14; o++) {
        var mote = new THREE.Mesh(
          new THREE.SphereGeometry(0.04, 8, 8),
          new THREE.MeshBasicMaterial({ color: 0xffe484 })
        );
        mote.userData = {
          angle: (o / 14) * Math.PI * 2,
          radius: 1.4 + (o % 3) * 0.32,
          yBase: 1.1 + (o % 5) * 0.45,
          speed: 0.45 + (o % 3) * 0.15
        };
        fxGroup.add(mote);
        animatedItems.floatingMotes.push(mote);
      }
    }

    // Canopy attachment info for ornaments & top
    var canopyInfo = {
      topY: trunkHeight + 0.85,
      layers: [],
      branchAnchors: []
    };

    var tierCount = lvl + 1; // Lv1: 2, Lv2: 3, Lv3: 4, Lv4: 5

    if (isPine) {
      var pineColor = speciesId === 'species_snow_pine' ? 0x1e5c45 : 0x1f6b3b;
      var pineMat = makeMat({ color: pineColor, roughness: 0.82, metalness: 0.04 });
      var snowCapMat = makeMat({ color: 0xf4f8ff, roughness: 0.65 });
      var startY = trunkHeight * 0.38;
      var span = trunkHeight * 0.78 + 0.55;
      for (var t = 0; t < tierCount; t++) {
        var frac = t / Math.max(1, tierCount - 1);
        var coneR = (1.38 - frac * 0.82) * trunkScale;
        var coneH = 1.05 - frac * 0.25;
        var cy = startY + frac * span;
        var cone = new THREE.Mesh(new THREE.ConeGeometry(coneR, coneH, 16), pineMat);
        cone.position.y = cy;
        cone.castShadow = true;
        cone.receiveShadow = true;
        canopySwayGroup.add(cone);

        if (speciesId === 'species_snow_pine') {
          var cap = new THREE.Mesh(new THREE.ConeGeometry(coneR * 0.92, coneH * 0.42, 16), snowCapMat);
          cap.position.y = cy + coneH * 0.3;
          canopySwayGroup.add(cap);
        }

        canopyInfo.layers.push({ y: cy - coneH * 0.25, radius: coneR * 0.88 });
      }
      canopyInfo.topY = startY + span + 0.52;
    } else {
      var foliageColor = 0x3ba858;
      var foliageOpts = { color: foliageColor, roughness: 0.78, metalness: 0.05 };
      if (speciesId === 'species_ipe') {
        foliageOpts = { color: 0xf4c430, roughness: 0.65, metalness: 0.08, emissive: 0x3b2800, emissiveIntensity: 0.22 };
      } else if (speciesId === 'species_cherry') {
        foliageOpts = { color: 0xffa6c9, roughness: 0.68, metalness: 0.04, emissive: 0x3d0d22, emissiveIntensity: 0.18 };
      } else if (speciesId === 'species_jacaranda') {
        foliageOpts = { color: 0x8e67e6, roughness: 0.68, metalness: 0.06, emissive: 0x220d4d, emissiveIntensity: 0.2 };
      } else if (isCrystal) {
        foliageOpts = {
          color: 0x7ad7ff,
          roughness: 0.12,
          metalness: 0.2,
          transparent: true,
          opacity: 0.82,
          emissive: 0x1e6091,
          emissiveIntensity: 0.35
        };
      } else if (isGolden) {
        foliageOpts = { color: 0xffd15c, roughness: 0.25, metalness: 0.85, emissive: 0x4d3300, emissiveIntensity: 0.2 };
      }
      var leafMat = makeMat(foliageOpts);

      var crownBaseY = trunkHeight * 0.82;
      var puffCount = 5 + tierCount * 3;
      for (var p = 0; p < puffCount; p++) {
        var ringIdx = p % tierCount;
        var ang = (p / puffCount) * Math.PI * 2 * 1.7;
        var dist = (0.35 + (ringIdx / tierCount) * 0.72) * trunkScale;
        var py = crownBaseY + 0.35 + (1 - ringIdx / tierCount) * 0.85;
        var pr = (0.52 + (p % 3) * 0.11) * (0.85 + trunkScale * 0.18);
        var geo = isCrystal
          ? new THREE.OctahedronGeometry(pr, 0)
          : new THREE.IcosahedronGeometry(pr, 1);
        var puff = new THREE.Mesh(geo, leafMat);
        puff.position.set(Math.cos(ang) * dist, py, Math.sin(ang) * dist);
        puff.castShadow = true;
        puff.receiveShadow = true;
        canopySwayGroup.add(puff);
      }

      // Top center cluster
      var centerGeo = isCrystal
        ? new THREE.OctahedronGeometry(0.65 * trunkScale, 0)
        : new THREE.IcosahedronGeometry(0.68 * trunkScale, 1);
      var centerPuff = new THREE.Mesh(centerGeo, leafMat);
      centerPuff.position.set(0, crownBaseY + 1.05, 0);
      centerPuff.castShadow = true;
      canopySwayGroup.add(centerPuff);

      canopyInfo.topY = crownBaseY + 1.05 + 0.68 * trunkScale;
      for (var l = 0; l < tierCount; l++) {
        canopyInfo.layers.push({
          y: crownBaseY + 0.2 + (l / tierCount) * 1.15,
          radius: (1.05 - (l / tierCount) * 0.38) * trunkScale
        });
      }
    }

    return canopyInfo;
  }

  // Tree Top Layer (7 items + top_none)
  function buildTopLayer(topId, topY) {
    if (!topId || topId === 'top_none') {
      return;
    }
    var holder = new THREE.Group();
    holder.position.set(0, topY + 0.18, 0);
    topGroup.add(holder);

    if (topId === 'top_xmas_star') {
      var starMat = makeMat({
        color: 0xffe066,
        roughness: 0.18,
        metalness: 0.88,
        emissive: 0xffb703,
        emissiveIntensity: 0.75
      });
      var s1 = new THREE.Mesh(new THREE.OctahedronGeometry(0.28, 0), starMat);
      var s2 = new THREE.Mesh(new THREE.OctahedronGeometry(0.28, 0), starMat);
      s2.rotation.z = Math.PI * 0.25;
      s2.scale.set(0.65, 1.35, 0.65);
      holder.add(s1, s2);
      animatedItems.rotatingTops.push(holder);
    } else if (topId === 'top_xmas_angel') {
      var goldMat = makeMat({ color: 0xffd670, roughness: 0.25, metalness: 0.85, emissive: 0x5c4000, emissiveIntensity: 0.3 });
      var robe = new THREE.Mesh(new THREE.ConeGeometry(0.18, 0.42, 12), goldMat);
      var head = new THREE.Mesh(new THREE.SphereGeometry(0.1, 12, 12), goldMat);
      head.position.y = 0.28;
      var halo = new THREE.Mesh(
        new THREE.TorusGeometry(0.12, 0.018, 8, 20),
        new THREE.MeshBasicMaterial({ color: 0xfff3b0 })
      );
      halo.rotation.x = Math.PI * 0.5;
      halo.position.y = 0.42;
      var wingL = new THREE.Mesh(new THREE.BoxGeometry(0.24, 0.16, 0.03), goldMat);
      wingL.position.set(-0.16, 0.12, -0.05);
      wingL.rotation.z = 0.4;
      var wingR = wingL.clone();
      wingR.position.x = 0.16;
      wingR.rotation.z = -0.4;
      holder.add(robe, head, halo, wingL, wingR);
      animatedItems.rotatingTops.push(holder);
    } else if (topId === 'top_xmas_santa_hat') {
      var redHat = new THREE.Mesh(
        new THREE.ConeGeometry(0.24, 0.44, 16),
        makeMat({ color: 0xd62828, roughness: 0.75 })
      );
      redHat.rotation.z = -0.22;
      redHat.position.y = 0.12;
      var furTrim = new THREE.Mesh(
        new THREE.TorusGeometry(0.23, 0.06, 10, 24),
        makeMat({ color: 0xffffff, roughness: 0.85 })
      );
      furTrim.rotation.x = Math.PI * 0.5;
      furTrim.position.y = -0.08;
      var pom = new THREE.Mesh(
        new THREE.SphereGeometry(0.08, 12, 12),
        makeMat({ color: 0xffffff, roughness: 0.85 })
      );
      pom.position.set(0.09, 0.34, 0);
      holder.add(redHat, furTrim, pom);
    } else if (topId === 'top_flower_crown') {
      var fCols = [0xff7eb6, 0xffe066, 0xff9f1c, 0xa8dadc, 0xf77f00];
      for (var i = 0; i < 8; i++) {
        var a = (i / 8) * Math.PI * 2;
        var fl = new THREE.Mesh(
          new THREE.DodecahedronGeometry(0.09, 0),
          makeMat({ color: fCols[i % fCols.length], roughness: 0.45 })
        );
        fl.position.set(Math.cos(a) * 0.24, 0, Math.sin(a) * 0.24);
        holder.add(fl);
      }
      animatedItems.rotatingTops.push(holder);
    } else if (topId === 'top_velvet_bow') {
      var bowMat = makeMat({ color: 0xc1121f, roughness: 0.65, metalness: 0.1 });
      var loopL = new THREE.Mesh(new THREE.TorusGeometry(0.16, 0.055, 10, 20), bowMat);
      loopL.position.set(-0.15, 0.06, 0);
      loopL.scale.set(1.2, 0.8, 0.7);
      var loopR = loopL.clone();
      loopR.position.x = 0.15;
      var knot = new THREE.Mesh(new THREE.SphereGeometry(0.08, 12, 12), bowMat);
      knot.position.y = 0.05;
      holder.add(loopL, loopR, knot);
    } else if (topId === 'top_crescent_moon') {
      var moonMat = makeMat({
        color: 0xffe699,
        roughness: 0.2,
        metalness: 0.75,
        emissive: 0xffc300,
        emissiveIntensity: 0.55
      });
      var arc = new THREE.Mesh(new THREE.TorusGeometry(0.22, 0.07, 12, 24, Math.PI * 1.35), moonMat);
      arc.rotation.z = Math.PI * 0.35;
      holder.add(arc);
      animatedItems.rotatingTops.push(holder);
    } else if (topId === 'top_cosmic_heart') {
      var heartMat = makeMat({
        color: 0xff66b3,
        roughness: 0.12,
        metalness: 0.25,
        emissive: 0xd91e78,
        emissiveIntensity: 0.65
      });
      var gem = new THREE.Mesh(new THREE.OctahedronGeometry(0.24, 0), heartMat);
      gem.scale.set(1.1, 1.2, 0.65);
      holder.add(gem);
      animatedItems.rotatingTops.push(holder);
    }
  }

  // Ornaments & Lights Layer (10 items + ornament_none)
  function buildOrnamentsLayer(ornamentIds, canopyInfo) {
    var active = ornamentIds.filter(function (id) {
      return id && id !== 'ornament_none';
    });
    if (active.length === 0 || canopyInfo.layers.length === 0) {
      return;
    }

    var bulbPalette = [0xff4d6d, 0xffd166, 0x06d6a0, 0x4cc9f0, 0xc77dff];
    active.forEach(function (ornId, idxOffset) {
      var count = ornId.indexOf('lights') >= 0 ? 22 : 14;
      for (var i = 0; i < count; i++) {
        var frac = i / count;
        var layerIdx = Math.min(
          canopyInfo.layers.length - 1,
          Math.floor(frac * canopyInfo.layers.length)
        );
        var layer = canopyInfo.layers[layerIdx];
        var angle = frac * Math.PI * 6 + idxOffset * 0.9;
        var x = Math.cos(angle) * (layer.radius + 0.04);
        var z = Math.sin(angle) * (layer.radius + 0.04);
        var y = layer.y + ((i % 3) - 1) * 0.12;

        if (ornId === 'ornament_warm_lights' || ornId === 'ornament_colorful_lights') {
          var isColorful = ornId === 'ornament_colorful_lights';
          var col = isColorful ? bulbPalette[i % bulbPalette.length] : 0xffe49e;
          var bMat = new THREE.MeshStandardMaterial({
            color: col,
            emissive: col,
            emissiveIntensity: 1.35,
            roughness: 0.2
          });
          var bulb = new THREE.Mesh(new THREE.SphereGeometry(0.055, 8, 8), bMat);
          bulb.position.set(x, y, z);
          bulb.userData = { phase: i * 0.6, colorful: isColorful };
          ornamentGroup.add(bulb);
          animatedItems.twinkleLights.push(bulb);
        } else if (ornId === 'ornament_xmas_balls') {
          var ballCol = i % 2 === 0 ? 0xd90429 : 0xffbe0b;
          var ball = new THREE.Mesh(
            new THREE.SphereGeometry(0.09, 12, 12),
            makeMat({ color: ballCol, metalness: 0.85, roughness: 0.18 })
          );
          ball.position.set(x, y, z);
          ornamentGroup.add(ball);
        } else if (ornId === 'ornament_xmas_canes') {
          var cane = new THREE.Mesh(
            new THREE.CylinderGeometry(0.025, 0.025, 0.22, 8),
            makeMat({ color: i % 2 === 0 ? 0xff3b3b : 0xffffff, roughness: 0.4 })
          );
          cane.position.set(x, y - 0.08, z);
          ornamentGroup.add(cane);
        } else if (ornId === 'ornament_xmas_bows') {
          var bow = new THREE.Mesh(
            new THREE.BoxGeometry(0.14, 0.08, 0.04),
            makeMat({ color: 0xc1121f, roughness: 0.6 })
          );
          bow.position.set(x, y, z);
          bow.lookAt(0, y, 0);
          ornamentGroup.add(bow);
        } else if (ornId === 'ornament_xmas_bells') {
          var bell = new THREE.Mesh(
            new THREE.ConeGeometry(0.08, 0.14, 10),
            makeMat({ color: 0xffd166, metalness: 0.85, roughness: 0.2 })
          );
          bell.position.set(x, y - 0.05, z);
          bell.userData = { phase: i * 0.7 };
          ornamentGroup.add(bell);
          animatedItems.swingingItems.push(bell);
        } else if (ornId === 'ornament_japanese_lanterns') {
          var lantern = new THREE.Mesh(
            new THREE.CylinderGeometry(0.075, 0.075, 0.14, 10),
            makeMat({ color: 0xff7b54, emissive: 0xff5400, emissiveIntensity: 0.7, roughness: 0.4 })
          );
          lantern.position.set(x, y - 0.06, z);
          ornamentGroup.add(lantern);
        } else if (ornId === 'ornament_xmas_gingerbread') {
          var gb = new THREE.Mesh(
            new THREE.BoxGeometry(0.11, 0.14, 0.04),
            makeMat({ color: 0xb5651d, roughness: 0.8 })
          );
          gb.position.set(x, y, z);
          gb.lookAt(0, y, 0);
          ornamentGroup.add(gb);
        } else if (ornId === 'ornament_crystal_hearts') {
          var ch = new THREE.Mesh(
            new THREE.OctahedronGeometry(0.085, 0),
            makeMat({ color: 0xff70a6, emissive: 0xc9184a, emissiveIntensity: 0.45, roughness: 0.15, metalness: 0.2 })
          );
          ch.position.set(x, y, z);
          ornamentGroup.add(ch);
        } else {
          // ornament_star_fruits
          var sf = new THREE.Mesh(
            new THREE.OctahedronGeometry(0.08, 0),
            makeMat({ color: 0xffe66d, emissive: 0xffb703, emissiveIntensity: 0.65, roughness: 0.25 })
          );
          sf.position.set(x, y, z);
          ornamentGroup.add(sf);
        }
      }
    });
  }

  // Companions & Ground Props Layer (10 items)
  function buildCompanionsLayer(equippedSet, coupleInitials, canopyInfo) {
    if (hasItem(equippedSet, 'companion_initials_plaque')) {
      var plaqueGrp = new THREE.Group();
      plaqueGrp.position.set(0.85, 0.25, 1.05);
      plaqueGrp.rotation.y = -0.35;

      var post = new THREE.Mesh(
        new THREE.CylinderGeometry(0.035, 0.04, 0.52, 8),
        makeMat({ color: 0x5c3a21, roughness: 0.9 })
      );
      post.position.y = -0.15;

      var texCanvas = document.createElement('canvas');
      texCanvas.width = 256;
      texCanvas.height = 128;
      var ctx = texCanvas.getContext('2d');
      ctx.fillStyle = '#7c4d2b';
      ctx.fillRect(0, 0, 256, 128);
      ctx.strokeStyle = '#d9a466';
      ctx.lineWidth = 8;
      ctx.strokeRect(8, 8, 240, 112);
      ctx.fillStyle = '#fff5dc';
      ctx.font = 'bold 54px sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText(coupleInitials || 'A & B', 128, 66);

      var plaqueTex = new THREE.CanvasTexture(texCanvas);
      var board = new THREE.Mesh(
        new THREE.BoxGeometry(0.68, 0.34, 0.06),
        makeMat({ map: plaqueTex, roughness: 0.7 })
      );
      board.position.y = 0.14;
      plaqueGrp.add(post, board);
      companionGroup.add(plaqueGrp);
    }

    if (hasItem(equippedSet, 'companion_forest_mushrooms')) {
      var mushPositions = [
        [-1.05, 0.0, 0.65],
        [-0.82, 0.0, 0.92],
        [1.1, 0.0, -0.55]
      ];
      mushPositions.forEach(function (pos) {
        var stem = new THREE.Mesh(
          new THREE.CylinderGeometry(0.04, 0.05, 0.16, 8),
          makeMat({ color: 0xf4efe6, roughness: 0.8 })
        );
        stem.position.set(pos[0], 0.08, pos[2]);
        var cap = new THREE.Mesh(
          new THREE.SphereGeometry(0.11, 12, 8, 0, Math.PI * 2, 0, Math.PI * 0.55),
          makeMat({ color: 0x56cfe1, emissive: 0x2ec4b6, emissiveIntensity: 0.75, roughness: 0.35 })
        );
        cap.position.set(pos[0], 0.15, pos[2]);
        companionGroup.add(stem, cap);
      });
    }

    if (hasItem(equippedSet, 'companion_wooden_swing')) {
      var swingPivot = new THREE.Group();
      var anchorY = canopyInfo.layers.length > 0 ? canopyInfo.layers[0].y : 1.5;
      swingPivot.position.set(-1.12, anchorY, 0.15);
      var ropeMat = makeMat({ color: 0xd4b483, roughness: 0.9 });
      var ropeL = new THREE.Mesh(new THREE.CylinderGeometry(0.014, 0.014, 0.88, 6), ropeMat);
      ropeL.position.set(-0.16, -0.44, 0);
      var ropeR = ropeL.clone();
      ropeR.position.x = 0.16;
      var seat = new THREE.Mesh(
        new THREE.BoxGeometry(0.42, 0.05, 0.18),
        makeMat({ color: 0x8d5524, roughness: 0.8 })
      );
      seat.position.set(0, -0.88, 0);
      swingPivot.add(ropeL, ropeR, seat);
      swingPivot.userData = { phase: 0.2 };
      companionGroup.add(swingPivot);
      animatedItems.swingingItems.push(swingPivot);
    }

    if (hasItem(equippedSet, 'companion_lovebirds')) {
      var birdCols = [0x4cc9f0, 0xff70a6];
      var birdY = canopyInfo.layers.length > 0 ? canopyInfo.layers[0].y + 0.18 : 1.7;
      for (var b = 0; b < 2; b++) {
        var bird = new THREE.Group();
        var body = new THREE.Mesh(
          new THREE.SphereGeometry(0.08, 10, 10),
          makeMat({ color: birdCols[b], roughness: 0.45 })
        );
        body.scale.set(1.2, 0.95, 0.9);
        var beak = new THREE.Mesh(
          new THREE.ConeGeometry(0.025, 0.06, 6),
          makeMat({ color: 0xffb703, roughness: 0.5 })
        );
        beak.rotation.z = b === 0 ? -Math.PI * 0.5 : Math.PI * 0.5;
        beak.position.x = b === 0 ? 0.1 : -0.1;
        bird.add(body, beak);
        bird.position.set(0.82 + b * 0.22, birdY, 0.55);
        companionGroup.add(bird);
      }
    }

    if (hasItem(equippedSet, 'companion_xmas_gifts')) {
      var gifts = [
        { x: -0.78, z: 0.92, s: 0.34, c: 0xd90429, r: 0xffd166 },
        { x: -0.45, z: 1.15, s: 0.26, c: 0x2b9348, r: 0xffffff },
        { x: 0.58, z: -0.95, s: 0.3, c: 0x3a86ff, r: 0xffd166 }
      ];
      gifts.forEach(function (g) {
        var box = new THREE.Mesh(
          new THREE.BoxGeometry(g.s, g.s, g.s),
          makeMat({ color: g.c, roughness: 0.45 })
        );
        box.position.set(g.x, g.s * 0.5, g.z);
        box.castShadow = true;
        var rib = new THREE.Mesh(
          new THREE.BoxGeometry(g.s * 1.04, g.s * 0.22, g.s * 1.04),
          makeMat({ color: g.r, roughness: 0.35 })
        );
        rib.position.copy(box.position);
        companionGroup.add(box, rib);
      });
    }

    if (hasItem(equippedSet, 'companion_xmas_stockings')) {
      var stY = canopyInfo.layers.length > 0 ? canopyInfo.layers[0].y - 0.15 : 1.3;
      for (var s = 0; s < 2; s++) {
        var sock = new THREE.Mesh(
          new THREE.BoxGeometry(0.11, 0.22, 0.08),
          makeMat({ color: s === 0 ? 0xd90429 : 0x2b9348, roughness: 0.7 })
        );
        sock.position.set(-0.5 + s * 1.0, stY, 0.72);
        companionGroup.add(sock);
      }
    }

    if (hasItem(equippedSet, 'companion_xmas_snowman')) {
      var sm = new THREE.Group();
      sm.position.set(-1.32, 0, 0.45);
      var snowMat = makeMat({ color: 0xf8fbff, roughness: 0.65 });
      var b1 = new THREE.Mesh(new THREE.SphereGeometry(0.24, 14, 14), snowMat);
      b1.position.y = 0.22;
      var b2 = new THREE.Mesh(new THREE.SphereGeometry(0.18, 14, 14), snowMat);
      b2.position.y = 0.54;
      var b3 = new THREE.Mesh(new THREE.SphereGeometry(0.13, 14, 14), snowMat);
      b3.position.y = 0.79;
      var scarf = new THREE.Mesh(
        new THREE.TorusGeometry(0.14, 0.04, 8, 16),
        makeMat({ color: 0xd90429, roughness: 0.7 })
      );
      scarf.rotation.x = Math.PI * 0.5;
      scarf.position.y = 0.67;
      var hat = new THREE.Mesh(
        new THREE.CylinderGeometry(0.1, 0.1, 0.18, 12),
        makeMat({ color: 0x22223b, roughness: 0.6 })
      );
      hat.position.y = 0.96;
      var nose = new THREE.Mesh(
        new THREE.ConeGeometry(0.03, 0.12, 8),
        makeMat({ color: 0xf77f00, roughness: 0.6 })
      );
      nose.rotation.x = Math.PI * 0.5;
      nose.position.set(0, 0.79, 0.16);
      sm.add(b1, b2, b3, scarf, hat, nose);
      companionGroup.add(sm);
    }

    if (hasItem(equippedSet, 'companion_xmas_sleigh')) {
      var sl = new THREE.Group();
      sl.position.set(1.38, 0.12, -0.35);
      sl.rotation.y = -0.6;
      var body = new THREE.Mesh(
        new THREE.BoxGeometry(0.46, 0.2, 0.28),
        makeMat({ color: 0xc1121f, roughness: 0.35, metalness: 0.2 })
      );
      var runnerMat = makeMat({ color: 0xffd166, metalness: 0.85, roughness: 0.2 });
      var r1 = new THREE.Mesh(new THREE.BoxGeometry(0.56, 0.03, 0.03), runnerMat);
      r1.position.set(0, -0.11, 0.11);
      var r2 = r1.clone();
      r2.position.z = -0.11;
      sl.add(body, r1, r2);
      companionGroup.add(sl);
    }

    if (hasItem(equippedSet, 'companion_fireflies')) {
      for (var ff = 0; ff < 18; ff++) {
        var fm = new THREE.Mesh(
          new THREE.SphereGeometry(0.035, 8, 8),
          new THREE.MeshBasicMaterial({ color: 0xd9ff66 })
        );
        fm.userData = {
          angle: (ff / 18) * Math.PI * 2,
          radius: 1.2 + (ff % 4) * 0.38,
          yBase: 0.8 + (ff % 5) * 0.45,
          speed: 0.35 + (ff % 3) * 0.14
        };
        fxGroup.add(fm);
        animatedItems.floatingMotes.push(fm);
      }
    }

    if (hasItem(equippedSet, 'companion_butterflies')) {
      var bfCols = [0xff70a6, 0x70d6ff, 0xffd670, 0xc77dff];
      for (var bf = 0; bf < 6; bf++) {
        var bGrp = new THREE.Group();
        var wMat = new THREE.MeshBasicMaterial({ color: bfCols[bf % bfCols.length], side: THREE.DoubleSide });
        var wL = new THREE.Mesh(new THREE.PlaneGeometry(0.09, 0.07), wMat);
        wL.position.x = -0.045;
        var wR = new THREE.Mesh(new THREE.PlaneGeometry(0.09, 0.07), wMat);
        wR.position.x = 0.045;
        bGrp.add(wL, wR);
        bGrp.userData = {
          angle: (bf / 6) * Math.PI * 2,
          radius: 1.35 + (bf % 2) * 0.35,
          yBase: 1.3 + (bf % 3) * 0.55,
          speed: 0.55 + bf * 0.06,
          wL: wL,
          wR: wR
        };
        fxGroup.add(bGrp);
        animatedItems.orbitingButterflies.push(bGrp);
      }
    }
  }

  // Ambient falling particles (snow for winter items, petals for cherry)
  function buildFallingParticles(speciesId, groundId, skyId) {
    var isSnow =
      speciesId === 'species_snow_pine' ||
      groundId === 'ground_xmas_snow' ||
      skyId === 'sky_xmas_village';
    var isSakura = speciesId === 'species_cherry';
    if (!isSnow && !isSakura) {
      return;
    }
    var count = 55;
    var pColor = isSnow ? 0xffffff : 0xffb3d1;
    var pSize = isSnow ? 0.045 : 0.055;
    for (var i = 0; i < count; i++) {
      var p = new THREE.Mesh(
        new THREE.SphereGeometry(pSize, 6, 6),
        new THREE.MeshBasicMaterial({ color: pColor, transparent: true, opacity: 0.85 })
      );
      p.position.set(
        (Math.random() - 0.5) * 6.5,
        Math.random() * 5.2 + 0.5,
        (Math.random() - 0.5) * 6.5
      );
      p.userData = {
        speed: 0.45 + Math.random() * 0.45,
        drift: Math.random() * Math.PI * 2
      };
      fxGroup.add(p);
      animatedItems.fallingParticles.push(p);
    }
  }

  // Tap Sparkle Burst System
  function buildTapSparkles() {
    var count = 36;
    var positions = new Float32Array(count * 3);
    for (var i = 0; i < count; i++) {
      positions[i * 3] = 0;
      positions[i * 3 + 1] = -20;
      positions[i * 3 + 2] = 0;
    }
    var geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
    var mat = new THREE.PointsMaterial({
      color: 0xffe066,
      size: 0.14,
      transparent: true,
      opacity: 0
    });
    var pts = new THREE.Points(geo, mat);
    pts.userData = {
      angles: Array.from({ length: count }, function (_, i) {
        return (i / count) * Math.PI * 2 * 3;
      }),
      radii: Array.from({ length: count }, function () {
        return 0.45 + Math.random() * 1.1;
      }),
      speeds: Array.from({ length: count }, function () {
        return 1.6 + Math.random() * 1.8;
      })
    };
    fxGroup.add(pts);
    animatedItems.tapSparkles = pts;
  }

  function triggerTapInteraction() {
    animatedItems.tapBurstTime = 0;
    animatedItems.swayImpulse = 1.0;
  }

  // Public state updater called from Flutter
  window.updateTreeState = function (payloadJson) {
    var data;
    try {
      data = typeof payloadJson === 'string' ? JSON.parse(payloadJson) : payloadJson;
    } catch (e) {
      return;
    }
    if (!data) return;

    var level = data.level || 1;
    var initials = data.coupleInitials || 'A & B';
    var ids = Array.isArray(data.equippedItemIds) ? data.equippedItemIds : [];

    var equippedSet = {};
    ids.forEach(function (id) {
      equippedSet[id] = true;
    });

    var skyId = findFirstMatch(equippedSet, 'sky_', 'sky_serene_morning');
    var groundId = findFirstMatch(equippedSet, 'ground_', 'ground_terracotta');
    var speciesId = findFirstMatch(equippedSet, 'species_', 'species_young_oak');
    var topId = findFirstMatch(equippedSet, 'top_', 'top_none');
    var ornamentIds = ids.filter(function (id) {
      return id.indexOf('ornament_') === 0;
    });

    clearSceneLayers();
    buildSkyLayer(skyId, equippedSet);
    buildGroundLayer(groundId);
    var canopyInfo = buildTreeAndCanopy(level, speciesId, equippedSet);
    buildTopLayer(topId, canopyInfo.topY);
    buildOrnamentsLayer(ornamentIds, canopyInfo);
    buildCompanionsLayer(equippedSet, initials, canopyInfo);
    buildFallingParticles(speciesId, groundId, skyId);
    buildTapSparkles();
  };

  // Pointer & Touch Orbit + Pinch + Tap controls
  var activePointers = {};
  var prevPinchDist = null;
  var dragMoved = 0;
  var isDragging = false;
  var lastPointer = { x: 0, y: 0 };

  canvas.addEventListener('pointerdown', function (e) {
    activePointers[e.pointerId] = { x: e.clientX, y: e.clientY };
    var count = Object.keys(activePointers).length;
    if (count === 1) {
      isDragging = true;
      dragMoved = 0;
      lastPointer = { x: e.clientX, y: e.clientY };
    } else {
      isDragging = false;
      prevPinchDist = null;
    }
  });

  canvas.addEventListener('pointermove', function (e) {
    if (!activePointers[e.pointerId]) return;
    activePointers[e.pointerId] = { x: e.clientX, y: e.clientY };
    var ids = Object.keys(activePointers);
    if (ids.length === 2) {
      var p1 = activePointers[ids[0]];
      var p2 = activePointers[ids[1]];
      var dist = Math.hypot(p1.x - p2.x, p1.y - p2.y);
      if (prevPinchDist !== null) {
        var delta = prevPinchDist - dist;
        orbit.targetRadius = Math.max(4.2, Math.min(11.5, orbit.targetRadius + delta * 0.015));
      }
      prevPinchDist = dist;
    } else if (isDragging && ids.length === 1) {
      var dx = e.clientX - lastPointer.x;
      var dy = e.clientY - lastPointer.y;
      dragMoved += Math.hypot(dx, dy);
      lastPointer = { x: e.clientX, y: e.clientY };
      orbit.velTheta = -dx * 0.0085;
      orbit.velPhi = -dy * 0.0065;
      orbit.theta += orbit.velTheta;
      orbit.phi = Math.max(0.28, Math.min(1.38, orbit.phi + orbit.velPhi));
    }
  });

  function onPointerEnd(e) {
    delete activePointers[e.pointerId];
    if (Object.keys(activePointers).length < 2) {
      prevPinchDist = null;
    }
    if (Object.keys(activePointers).length === 0) {
      if (isDragging && dragMoved < 8) {
        triggerTapInteraction();
      }
      isDragging = false;
    }
  }
  canvas.addEventListener('pointerup', onPointerEnd);
  canvas.addEventListener('pointercancel', onPointerEnd);

  canvas.addEventListener(
    'wheel',
    function (e) {
      e.preventDefault();
      orbit.targetRadius = Math.max(4.2, Math.min(11.5, orbit.targetRadius + e.deltaY * 0.0045));
    },
    { passive: false }
  );

  // Resize handler
  window.addEventListener('resize', function () {
    var w = Math.max(window.innerWidth, 1);
    var h = Math.max(window.innerHeight, 1);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
    renderer.setSize(w, h, false);
  });

  // Render Loop
  var lastTime = performance.now();
  function animate(now) {
    requestAnimationFrame(animate);
    var dt = Math.min((now - lastTime) * 0.001, 0.05);
    lastTime = now;
    var t = now * 0.001;

    // Smooth orbit inertia + gentle idle auto-rotation
    if (!isDragging) {
      orbit.theta += orbit.velTheta + 0.0022;
      orbit.phi = Math.max(0.28, Math.min(1.38, orbit.phi + orbit.velPhi));
      orbit.velTheta *= 0.90;
      orbit.velPhi *= 0.90;
    }
    orbit.radius += (orbit.targetRadius - orbit.radius) * 0.14;
    updateCameraPosition();

    // Canopy wind sway + tap sway impulse
    animatedItems.swayImpulse *= 0.93;
    var swayAmp = 0.016 + animatedItems.swayImpulse * 0.055;
    canopySwayGroup.rotation.z = Math.sin(t * 1.45) * swayAmp;
    canopySwayGroup.rotation.x = Math.cos(t * 1.1) * swayAmp * 0.65;

    // Rotating tops / golden aura
    for (var rt = 0; rt < animatedItems.rotatingTops.length; rt++) {
      animatedItems.rotatingTops[rt].rotation.y += dt * 0.65;
    }

    // Twinkling lights
    for (var tl = 0; tl < animatedItems.twinkleLights.length; tl++) {
      var bulb = animatedItems.twinkleLights[tl];
      var pulse = 0.65 + 0.75 * (0.5 + 0.5 * Math.sin(t * 3.2 + bulb.userData.phase));
      bulb.material.emissiveIntensity = pulse;
    }

    // Swinging ornaments / swing
    for (var sw = 0; sw < animatedItems.swingingItems.length; sw++) {
      var item = animatedItems.swingingItems[sw];
      item.rotation.z = Math.sin(t * 1.8 + (item.userData.phase || 0)) * 0.12;
    }

    // Floating motes & fireflies
    for (var fm = 0; fm < animatedItems.floatingMotes.length; fm++) {
      var mote = animatedItems.floatingMotes[fm];
      var ud = mote.userData;
      var ang = ud.angle + t * ud.speed;
      mote.position.set(
        Math.cos(ang) * ud.radius,
        ud.yBase + Math.sin(t * 2.1 + ud.angle) * 0.18,
        Math.sin(ang) * ud.radius
      );
    }

    // Orbiting butterflies
    for (var bf = 0; bf < animatedItems.orbitingButterflies.length; bf++) {
      var bGrp = animatedItems.orbitingButterflies[bf];
      var bud = bGrp.userData;
      var bang = bud.angle + t * bud.speed;
      bGrp.position.set(
        Math.cos(bang) * bud.radius,
        bud.yBase + Math.sin(t * 3.0 + bud.angle) * 0.22,
        Math.sin(bang) * bud.radius
      );
      bGrp.rotation.y = -bang;
      var flap = Math.sin(t * 14 + bf) * 0.75;
      bud.wL.rotation.y = flap;
      bud.wR.rotation.y = -flap;
    }

    // Falling snow / petals
    for (var fp = 0; fp < animatedItems.fallingParticles.length; fp++) {
      var part = animatedItems.fallingParticles[fp];
      part.position.y -= part.userData.speed * dt;
      part.position.x += Math.sin(t + part.userData.drift) * 0.15 * dt;
      if (part.position.y < -0.1) {
        part.position.y = 5.2;
      }
    }

    // Aurora waves
    for (var au = 0; au < animatedItems.auroraMeshes.length; au++) {
      var am = animatedItems.auroraMeshes[au];
      var posAttr = am.geometry.attributes.position;
      var base = am.userData.basePositions;
      for (var vi = 0; vi < posAttr.count; vi++) {
        var bx = base[vi * 3];
        posAttr.setZ(vi, Math.sin(bx * 0.45 + t * 1.4 + am.userData.phase) * 0.65);
      }
      posAttr.needsUpdate = true;
    }

    // Shooting stars
    for (var ss = 0; ss < animatedItems.shootingStars.length; ss++) {
      var st = animatedItems.shootingStars[ss];
      var cycle = (t * st.userData.speed + st.userData.offset) % 1;
      st.position.x = -9 + cycle * 18;
      st.position.y = 10 - cycle * 6;
    }

    // Tap golden sparkle wave
    if (animatedItems.tapSparkles && animatedItems.tapBurstTime >= 0) {
      animatedItems.tapBurstTime += dt;
      var bt = animatedItems.tapBurstTime;
      var pts = animatedItems.tapSparkles;
      if (bt > 1.6) {
        pts.material.opacity = 0;
        animatedItems.tapBurstTime = -10;
      } else {
        pts.material.opacity = Math.sin((bt / 1.6) * Math.PI);
        var arr = pts.geometry.attributes.position.array;
        for (var si = 0; si < pts.userData.angles.length; si++) {
          var sa = pts.userData.angles[si] + bt * 1.8;
          var sr = pts.userData.radii[si] * (1.0 - bt * 0.28);
          arr[si * 3] = Math.cos(sa) * sr;
          arr[si * 3 + 1] = bt * pts.userData.speeds[si] * 1.35;
          arr[si * 3 + 2] = Math.sin(sa) * sr;
        }
        pts.geometry.attributes.position.needsUpdate = true;
      }
    }

    renderer.render(scene, camera);
  }

  // Initial default scene before Flutter sends state
  window.updateTreeState({
    level: 1,
    coupleInitials: 'A & B',
    equippedItemIds: [
      'sky_serene_morning',
      'ground_terracotta',
      'species_young_oak',
      'top_none',
      'ornament_none',
      'companion_initials_plaque'
    ]
  });
  requestAnimationFrame(animate);
})();
