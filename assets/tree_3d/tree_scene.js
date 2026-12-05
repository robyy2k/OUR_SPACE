(function () {
  'use strict';

  if (typeof THREE === 'undefined') return;
  var canvas = document.getElementById('tree-canvas');
  if (!canvas) return;

  function postBridgeMessage(payload) {
    var msg = typeof payload === 'string' ? payload : JSON.stringify(payload);
    try {
      if (window.OurSpaceBridge && typeof window.OurSpaceBridge.postMessage === 'function') {
        window.OurSpaceBridge.postMessage(msg);
      } else if (
        window.webkit &&
        window.webkit.messageHandlers &&
        window.webkit.messageHandlers.ourSpaceBridge
      ) {
        window.webkit.messageHandlers.ourSpaceBridge.postMessage(msg);
      }
    } catch (_) {}
  }

  // Renderer (Blender-like PBR + mobile 4GB RAM friendly pixelRatio <= 1.75)
  var renderer = new THREE.WebGLRenderer({
    canvas: canvas,
    antialias: true,
    powerPreference: 'high-performance',
    alpha: false
  });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.75));
  renderer.setSize(window.innerWidth, window.innerHeight, false);
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  renderer.outputEncoding = THREE.sRGBEncoding;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.1;

  var scene = new THREE.Scene();
  scene.background = new THREE.Color(0x0c1733);
  scene.fog = new THREE.FogExp2(0x0c1733, 0.022);

  // RoomEnvironment PMREM reflections (Blender studio look)
  if (typeof THREE.RoomEnvironment === 'function') {
    var pmremGenerator = new THREE.PMREMGenerator(renderer);
    pmremGenerator.compileEquirectangularShader();
    scene.environment = pmremGenerator.fromScene(
      new THREE.RoomEnvironment(),
      0.04
    ).texture;
  }

  var camera = new THREE.PerspectiveCamera(
    42,
    Math.max(window.innerWidth, 1) / Math.max(window.innerHeight, 1),
    0.1,
    120
  );
  camera.position.set(2.4, 2.5, 6.2);

  var controls = new THREE.OrbitControls(camera, canvas);
  controls.target.set(0, 1.45, 0);
  controls.enableDamping = true;
  controls.dampingFactor = 0.08;
  controls.minDistance = 3.8;
  controls.maxDistance = 11.2;
  controls.minPolarAngle = 0.25;
  controls.maxPolarAngle = 1.42;
  controls.autoRotate = true;
  controls.autoRotateSpeed = 0.45;
  controls.update();

  window.resetTreeCamera = function () {
    camera.position.set(2.4, 2.5, 6.2);
    controls.target.set(0, 1.45, 0);
    controls.update();
  };

  // Lighting
  var hemiLight = new THREE.HemisphereLight(0xd4e8ff, 0x26324d, 0.72);
  scene.add(hemiLight);

  var dirLight = new THREE.DirectionalLight(0xfff1d6, 1.45);
  dirLight.position.set(4.5, 8.5, 5.0);
  dirLight.castShadow = true;
  dirLight.shadow.mapSize.width = 1024;
  dirLight.shadow.mapSize.height = 1024;
  dirLight.shadow.camera.near = 1.0;
  dirLight.shadow.camera.far = 22.0;
  var d = 4.6;
  dirLight.shadow.camera.left = -d;
  dirLight.shadow.camera.right = d;
  dirLight.shadow.camera.top = d;
  dirLight.shadow.camera.bottom = -d;
  dirLight.shadow.bias = -0.0005;
  scene.add(dirLight);

  var rimLight = new THREE.DirectionalLight(0x7fb4ff, 0.55);
  rimLight.position.set(-5.0, 4.2, -4.5);
  scene.add(rimLight);

  // Scene Layer Groups
  var skyGroup = new THREE.Group();
  var groundGroup = new THREE.Group();
  var treeGroup = new THREE.Group();
  var canopySwayGroup = new THREE.Group();
  var topGroup = new THREE.Group();
  var autoOrnamentGroup = new THREE.Group();
  var placedOrnamentGroup = new THREE.Group();
  var companionGroup = new THREE.Group();
  var fxGroup = new THREE.Group();

  scene.add(skyGroup);
  scene.add(groundGroup);
  scene.add(treeGroup);
  treeGroup.add(canopySwayGroup);
  canopySwayGroup.add(topGroup);
  canopySwayGroup.add(autoOrnamentGroup);
  canopySwayGroup.add(placedOrnamentGroup);
  scene.add(companionGroup);
  scene.add(fxGroup);

  // Magnetic Snap Marker for 3D Drag & Drop
  var snapMarker = new THREE.Mesh(
    new THREE.SphereGeometry(0.11, 16, 16),
    new THREE.MeshBasicMaterial({
      color: 0xffe066,
      transparent: true,
      opacity: 0.88
    })
  );
  snapMarker.visible = false;
  scene.add(snapMarker);

  // Selection Ring for moving/removing placed ornaments
  var selectionRing = new THREE.Mesh(
    new THREE.TorusGeometry(0.18, 0.025, 10, 24),
    new THREE.MeshBasicMaterial({ color: 0x4cc9f0 })
  );
  selectionRing.visible = false;
  scene.add(selectionRing);

  // GLTF & Draco Loaders
  var dracoLoader = null;
  if (typeof THREE.DRACOLoader === 'function') {
    dracoLoader = new THREE.DRACOLoader();
    dracoLoader.setDecoderPath('/assets/tree_3d/draco/');
  }
  var gltfLoader = new THREE.GLTFLoader();
  if (dracoLoader) {
    gltfLoader.setDRACOLoader(dracoLoader);
  }

  var glbCache = {};
  var packPrefabs = {}; // name -> THREE.Object3D (normalized)
  var packLoaded = false;
  var currentState = {
    level: 1,
    coupleInitials: 'A & B',
    selectedTreeModel: 'species_young_oak',
    equippedItemIds: [
      'sky_serene_morning',
      'ground_terracotta',
      'species_young_oak',
      'top_none',
      'ornament_none',
      'companion_initials_plaque'
    ],
    placedOrnaments: []
  };

  var treeCollisionMeshes = [];
  var groundCollisionMeshes = [];
  var currentTreeTopY = 2.8;

  var animated = {
    twinkleLights: [],
    swingingItems: [],
    floatingMotes: [],
    fallingParticles: [],
    rotatingTops: [],
    auroraMeshes: [],
    shootingStars: [],
    tapSparkles: null,
    tapBurstTime: -10,
    swayImpulse: 0
  };

  function normalizeModel(obj, targetHeight) {
    obj.traverse(function (child) {
      if (child.isMesh) {
        child.castShadow = true;
        child.receiveShadow = true;
      }
    });
    var box = new THREE.Box3().setFromObject(obj);
    var size = new THREE.Vector3();
    var center = new THREE.Vector3();
    box.getSize(size);
    box.getCenter(center);
    var maxDim = Math.max(size.y, 0.001);
    var s = targetHeight / maxDim;
    obj.scale.multiplyScalar(s);

    box.setFromObject(obj);
    box.getCenter(center);
    obj.position.x -= center.x;
    obj.position.z -= center.z;
    obj.position.y -= box.min.y;
    return obj;
  }

  function centerModelAtOrigin(obj, targetSize) {
    obj.traverse(function (child) {
      if (child.isMesh) {
        child.castShadow = true;
        child.receiveShadow = true;
      }
    });
    var box = new THREE.Box3().setFromObject(obj);
    var size = new THREE.Vector3();
    var center = new THREE.Vector3();
    box.getSize(size);
    var maxDim = Math.max(size.x, size.y, size.z, 0.001);
    var s = targetSize / maxDim;
    obj.scale.multiplyScalar(s);
    box.setFromObject(obj);
    box.getCenter(center);
    obj.position.sub(center);
    return obj;
  }

  function loadGlb(url, onDone) {
    if (glbCache[url]) {
      onDone(glbCache[url].clone(true));
      return;
    }
    gltfLoader.load(
      url,
      function (gltf) {
        glbCache[url] = gltf.scene;
        onDone(gltf.scene.clone(true));
      },
      undefined,
      function () {}
    );
  }

  function preloadChristmasPack() {
    if (packLoaded) return;
    gltfLoader.load(
      '/assets/models_3d/christmas_pack.glb',
      function (gltf) {
        packLoaded = true;
        var root = gltf.scene;
        // Walk down single-child wrappers (Sketchfab_model -> fbx -> RootNode)
        while (root.children && root.children.length === 1) {
          root = root.children[0];
        }
        var extractedNames = [];
        (root.children || []).forEach(function (child) {
          var clone = child.clone(true);
          clone.position.set(0, 0, 0);
          clone.rotation.set(0, 0, 0);
          clone.scale.set(1, 1, 1);
          var wrapper = new THREE.Group();
          wrapper.add(clone);
          centerModelAtOrigin(wrapper, 0.28);
          packPrefabs[child.name] = wrapper;
          extractedNames.push(child.name);
        });
        postBridgeMessage({ type: 'packLoaded', prefabs: extractedNames });
        rebuildPlacedOrnaments();
      },
      undefined,
      function () {}
    );
  }

  function clearGroup(group) {
    while (group.children.length > 0) {
      var c = group.children[0];
      group.remove(c);
    }
  }

  function makeMat(opts) {
    return new THREE.MeshStandardMaterial(opts);
  }

  function hasItem(set, id) {
    return !!set[id];
  }

  function findFirstMatch(set, prefix, fallback) {
    var keys = Object.keys(set);
    for (var i = 0; i < keys.length; i++) {
      if (keys[i].indexOf(prefix) === 0 && set[keys[i]]) return keys[i];
    }
    return fallback;
  }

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
    skyGroup.add(new THREE.Mesh(skyGeo, skyMat));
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
    skyGroup.add(
      new THREE.Points(
        geo,
        new THREE.PointsMaterial({ color: colorHex, size: size || 0.16, transparent: true, opacity: 0.9 })
      )
    );
  }

  function buildSkyLayer(skyId, equippedSet) {
    clearGroup(skyGroup);
    animated.auroraMeshes = [];
    animated.shootingStars = [];

    if (skyId === 'sky_serene_morning') {
      buildSkyDome(0x4f95ff, 0x8ec5fc, 0xffe2c7);
      hemiLight.intensity = 0.95;
      dirLight.color.setHex(0xfff5e0);
      dirLight.intensity = 1.45;
      var sun = new THREE.Mesh(
        new THREE.SphereGeometry(0.95, 24, 24),
        new THREE.MeshBasicMaterial({ color: 0xffe596 })
      );
      sun.position.set(8, 10, -14);
      skyGroup.add(sun);
    } else if (skyId === 'sky_golden_afternoon') {
      buildSkyDome(0x3f6ec9, 0xff9f68, 0xffd27f);
      dirLight.color.setHex(0xffc978);
      dirLight.intensity = 1.55;
    } else if (skyId === 'sky_beach_sunset') {
      buildSkyDome(0x28215c, 0xc84b7a, 0xff9d5c);
      dirLight.color.setHex(0xff8e63);
    } else if (skyId === 'sky_full_moon') {
      buildSkyDome(0x070d1f, 0x132247, 0x243b6b);
      addStarfield(180, 0xffffff, 0.14);
      var moon = new THREE.Mesh(
        new THREE.SphereGeometry(1.05, 24, 24),
        new THREE.MeshBasicMaterial({ color: 0xfff6d1 })
      );
      moon.position.set(6.5, 8.8, -14);
      skyGroup.add(moon);
    } else if (skyId === 'sky_meteor_shower') {
      buildSkyDome(0x050816, 0x0f1a3a, 0x1c2f5c);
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
        animated.shootingStars.push(mMesh);
      }
    } else if (skyId === 'sky_aurora_boreal') {
      buildSkyDome(0x03111c, 0x092b3b, 0x11474d);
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
        animated.auroraMeshes.push(aMesh);
      }
    } else if (skyId === 'sky_galaxy_nebula') {
      buildSkyDome(0x090418, 0x26104a, 0x4b185c);
      addStarfield(280, 0xffe6ff, 0.17);
    } else if (skyId === 'sky_xmas_village') {
      buildSkyDome(0x071329, 0x122b4d, 0x284d78);
      addStarfield(160, 0xffffff, 0.14);
    } else {
      buildSkyDome(0x1b1236, 0x5c2d5e, 0xd48c46);
      addStarfield(140, 0xffe7a8, 0.15);
    }

    if (hasItem(equippedSet, 'sky_couple_golden_aura')) {
      var auraHalo = new THREE.Mesh(
        new THREE.TorusGeometry(2.45, 0.05, 12, 48),
        new THREE.MeshBasicMaterial({ color: 0xffd970, transparent: true, opacity: 0.78 })
      );
      auraHalo.rotation.x = Math.PI * 0.5;
      auraHalo.position.y = 0.25;
      skyGroup.add(auraHalo);
    }
  }

  function buildGroundLayer(groundId) {
    clearGroup(groundGroup);
    groundCollisionMeshes = [];

    // Invisible wide ground plane for raycasting companions
    var rayPlane = new THREE.Mesh(
      new THREE.CylinderGeometry(3.1, 3.1, 0.04, 32),
      new THREE.MeshBasicMaterial({ visible: false })
    );
    rayPlane.position.y = 0.0;
    groundGroup.add(rayPlane);
    groundCollisionMeshes.push(rayPlane);

    if (groundId === 'ground_terracotta') {
      var pot = new THREE.Mesh(
        new THREE.CylinderGeometry(1.18, 0.85, 0.92, 24),
        makeMat({ color: 0xc96444, roughness: 0.75, metalness: 0.06 })
      );
      pot.position.y = -0.46;
      pot.castShadow = true;
      pot.receiveShadow = true;
      var soil = new THREE.Mesh(
        new THREE.CylinderGeometry(1.1, 1.1, 0.1, 24),
        makeMat({ color: 0x4b3324, roughness: 0.95 })
      );
      soil.position.y = -0.02;
      soil.receiveShadow = true;
      groundGroup.add(pot, soil);
      groundCollisionMeshes.push(soil);
    } else if (groundId === 'ground_royal_ceramic') {
      var gPot = new THREE.Mesh(
        new THREE.CylinderGeometry(1.22, 0.88, 0.95, 28),
        makeMat({ color: 0xf4c861, roughness: 0.22, metalness: 0.82 })
      );
      gPot.position.y = -0.47;
      gPot.receiveShadow = true;
      groundGroup.add(gPot);
    } else if (groundId === 'ground_xmas_snow') {
      var snowHill = new THREE.Mesh(
        new THREE.SphereGeometry(2.7, 28, 16, 0, Math.PI * 2, 0, Math.PI * 0.34),
        makeMat({ color: 0xf2f7ff, roughness: 0.65, metalness: 0.05 })
      );
      snowHill.position.y = -1.92;
      snowHill.receiveShadow = true;
      groundGroup.add(snowHill);
      groundCollisionMeshes.push(snowHill);
    } else if (groundId === 'ground_zen_garden') {
      var sand = new THREE.Mesh(
        new THREE.CylinderGeometry(2.35, 2.45, 0.28, 32),
        makeMat({ color: 0xe8dcc4, roughness: 0.92 })
      );
      sand.position.y = -0.14;
      sand.receiveShadow = true;
      groundGroup.add(sand);
      groundCollisionMeshes.push(sand);
    } else if (groundId === 'ground_marble_pedestal') {
      var ped = new THREE.Mesh(
        new THREE.CylinderGeometry(1.48, 1.7, 0.62, 8),
        makeMat({ color: 0xd8f0ff, roughness: 0.14, metalness: 0.2 })
      );
      ped.position.y = -0.31;
      ped.receiveShadow = true;
      groundGroup.add(ped);
    } else if (groundId === 'ground_mirrored_lake') {
      var lake = new THREE.Mesh(
        new THREE.CylinderGeometry(2.85, 2.85, 0.1, 36),
        makeMat({ color: 0x3b8eea, roughness: 0.08, metalness: 0.85 })
      );
      lake.position.y = -0.14;
      lake.receiveShadow = true;
      groundGroup.add(lake);
    } else if (groundId === 'ground_floating_island') {
      var disk = new THREE.Mesh(
        new THREE.CylinderGeometry(2.05, 1.75, 0.36, 14),
        makeMat({ color: 0x4ca662, roughness: 0.85 })
      );
      disk.position.y = -0.16;
      disk.receiveShadow = true;
      var cone = new THREE.Mesh(
        new THREE.ConeGeometry(1.7, 1.45, 9),
        makeMat({ color: 0x6b5b53, roughness: 0.92 })
      );
      cone.rotation.x = Math.PI;
      cone.position.y = -1.04;
      groundGroup.add(disk, cone);
      groundCollisionMeshes.push(disk);
    } else {
      // ground_flower_lawn
      var hill = new THREE.Mesh(
        new THREE.SphereGeometry(2.55, 28, 16, 0, Math.PI * 2, 0, Math.PI * 0.35),
        makeMat({ color: 0x4aa858, roughness: 0.88 })
      );
      hill.position.y = -1.78;
      hill.receiveShadow = true;
      groundGroup.add(hill);
      groundCollisionMeshes.push(hill);
    }
  }

  function registerTreeCollision(obj) {
    obj.traverse(function (child) {
      if (child.isMesh) {
        child.castShadow = true;
        child.receiveShadow = true;
        treeCollisionMeshes.push(child);
      }
    });
  }

  function buildTreeMesh(level, speciesId) {
    // Remove previous tree meshes inside canopySwayGroup (keep topGroup, autoOrnamentGroup, placedOrnamentGroup)
    for (var i = canopySwayGroup.children.length - 1; i >= 0; i--) {
      var ch = canopySwayGroup.children[i];
      if (ch !== topGroup && ch !== autoOrnamentGroup && ch !== placedOrnamentGroup) {
        canopySwayGroup.remove(ch);
      }
    }
    treeCollisionMeshes = [];

    var lvl = Math.max(1, Math.min(4, level || 1));
    var targetH = 2.45 + (lvl - 1) * 0.25;
    currentTreeTopY = targetH + 0.08;

    // GLB real models for pine_tree.glb & snow_christmas_tree.glb
    if (speciesId === 'species_xmas_pine' || speciesId === 'species_snow_pine') {
      var glbUrl =
        speciesId === 'species_snow_pine'
          ? '/assets/models_3d/snow_christmas_tree.glb'
          : '/assets/models_3d/pine_tree.glb';

      // Immediate procedural placeholder while GLB loads
      var placeholder = new THREE.Group();
      var pMat = makeMat({
        color: speciesId === 'species_snow_pine' ? 0x26634b : 0x1f6b3b,
        roughness: 0.8
      });
      var trunk = new THREE.Mesh(
        new THREE.CylinderGeometry(0.14, 0.28, targetH * 0.5, 12),
        makeMat({ color: 0x6b452b, roughness: 0.9 })
      );
      trunk.position.y = targetH * 0.25;
      placeholder.add(trunk);
      for (var t = 0; t < lvl + 1; t++) {
        var frac = t / (lvl + 1);
        var c = new THREE.Mesh(
          new THREE.ConeGeometry(1.2 - frac * 0.72, 0.95, 14),
          pMat
        );
        c.position.y = 0.75 + frac * (targetH - 0.85);
        placeholder.add(c);
      }
      canopySwayGroup.add(placeholder);
      registerTreeCollision(placeholder);

      loadGlb(glbUrl, function (model) {
        // Ensure we still want this species
        var activeSpecies = currentState.selectedTreeModel || speciesId;
        if (activeSpecies !== speciesId) return;
        canopySwayGroup.remove(placeholder);
        treeCollisionMeshes = [];
        normalizeModel(model, targetH);
        canopySwayGroup.add(model);
        registerTreeCollision(model);
        var box = new THREE.Box3().setFromObject(model);
        currentTreeTopY = box.max.y + 0.04;
      });
      return;
    }

    // Stylized PBR trees for other species
    var trunkScale = [0, 0.78, 0.9, 1.04, 1.16][lvl];
    var trunkH = targetH * 0.62;
    var isCrystal = speciesId === 'species_crystal_mystic';
    var isGolden = speciesId === 'species_golden_eternity';

    var trunkMat = isCrystal
      ? makeMat({ color: 0x99d9ff, roughness: 0.15, metalness: 0.25, transparent: true, opacity: 0.85 })
      : isGolden
        ? makeMat({ color: 0xd9a441, roughness: 0.28, metalness: 0.82 })
        : makeMat({ color: 0x6b452b, roughness: 0.9 });

    var styGroup = new THREE.Group();
    var styTrunk = new THREE.Mesh(
      new THREE.CylinderGeometry(0.15 * trunkScale, 0.3 * trunkScale, trunkH, 14),
      trunkMat
    );
    styTrunk.position.y = trunkH * 0.5;
    styGroup.add(styTrunk);

    var leafOpts = { color: 0x3ba858, roughness: 0.78 };
    if (speciesId === 'species_ipe') leafOpts = { color: 0xf4c430, roughness: 0.65 };
    else if (speciesId === 'species_cherry') leafOpts = { color: 0xffa6c9, roughness: 0.68 };
    else if (speciesId === 'species_jacaranda') leafOpts = { color: 0x8e67e6, roughness: 0.68 };
    else if (isCrystal) leafOpts = { color: 0x7ad7ff, roughness: 0.14, metalness: 0.22, transparent: true, opacity: 0.84 };
    else if (isGolden) leafOpts = { color: 0xffd15c, roughness: 0.25, metalness: 0.85 };

    var leafMat = makeMat(leafOpts);
    var puffs = 6 + lvl * 3;
    for (var p = 0; p < puffs; p++) {
      var ang = (p / puffs) * Math.PI * 2 * 1.6;
      var ring = p % (lvl + 1);
      var dist = (0.32 + (ring / (lvl + 1)) * 0.68) * trunkScale;
      var py = trunkH * 0.85 + 0.3 + (1 - ring / (lvl + 1)) * 0.8;
      var pr = 0.52 * trunkScale;
      var geo = isCrystal
        ? new THREE.OctahedronGeometry(pr, 0)
        : new THREE.IcosahedronGeometry(pr, 1);
      var puff = new THREE.Mesh(geo, leafMat);
      puff.position.set(Math.cos(ang) * dist, py, Math.sin(ang) * dist);
      styGroup.add(puff);
    }
    var crown = new THREE.Mesh(
      isCrystal ? new THREE.OctahedronGeometry(0.62 * trunkScale, 0) : new THREE.IcosahedronGeometry(0.65 * trunkScale, 1),
      leafMat
    );
    crown.position.set(0, targetH - 0.35, 0);
    styGroup.add(crown);

    canopySwayGroup.add(styGroup);
    registerTreeCollision(styGroup);
    currentTreeTopY = targetH + 0.05;
  }

  // Create a 3D mesh for any itemId (using christmas_pack.glb prefabs, snowman.glb, christmas_star.glb, or PBR)
  function createOrnamentMesh(itemId, meshIndex) {
    var prefabMap = {
      ornament_xmas_balls: 'WBA_Decoration_Baubles',
      ornament_xmas_bows: 'WBA_Decoration_Bow',
      ornament_xmas_canes: 'WBA_Decoration_StockingCandyCane',
      ornament_warm_lights: 'WBA_Decoration_LightString',
      ornament_colorful_lights: 'WBA_Decoration_LightString',
      ornament_xmas_gingerbread: 'WBA_Decoration_SantaOrnament',
      top_velvet_bow: 'WBA_Decoration_Bow',
      top_xmas_santa_hat: 'WBA_Decoration_SantaOrnament',
      top_xmas_star: 'WBA_Decoration_StarTopper',
      companion_xmas_stockings: 'WBA_Decoration_StockingCandyCane'
    };

    var prefabName = prefabMap[itemId];
    if (prefabName && packPrefabs[prefabName]) {
      return packPrefabs[prefabName].clone(true);
    }

    if (itemId === 'top_xmas_star') {
      var starHolder = new THREE.Group();
      loadGlb('/assets/models_3d/christmas_star.glb', function (m) {
        normalizeModel(m, 0.42);
        starHolder.add(m);
      });
      return starHolder;
    }

    if (itemId === 'companion_xmas_snowman') {
      var smHolder = new THREE.Group();
      loadGlb('/assets/models_3d/snowman.glb', function (m) {
        normalizeModel(m, 0.92);
        smHolder.add(m);
      });
      return smHolder;
    }

    // Procedural PBR fallback / dedicated ornaments
    if (itemId === 'ornament_xmas_bells') {
      return new THREE.Mesh(
        new THREE.ConeGeometry(0.11, 0.18, 12),
        makeMat({ color: 0xffd166, metalness: 0.85, roughness: 0.2 })
      );
    }
    if (itemId === 'ornament_crystal_hearts' || itemId === 'top_cosmic_heart') {
      return new THREE.Mesh(
        new THREE.OctahedronGeometry(0.13, 0),
        makeMat({ color: 0xff66b3, emissive: 0xc9184a, emissiveIntensity: 0.5, roughness: 0.15 })
      );
    }
    if (itemId === 'ornament_japanese_lanterns') {
      return new THREE.Mesh(
        new THREE.CylinderGeometry(0.09, 0.09, 0.18, 12),
        makeMat({ color: 0xff7b54, emissive: 0xff5400, emissiveIntensity: 0.65, roughness: 0.4 })
      );
    }
    if (itemId === 'companion_xmas_gifts') {
      var g = new THREE.Group();
      var box = new THREE.Mesh(
        new THREE.BoxGeometry(0.32, 0.32, 0.32),
        makeMat({ color: meshIndex % 2 === 0 ? 0xd90429 : 0x2b9348, roughness: 0.45 })
      );
      box.position.y = 0.16;
      var rib = new THREE.Mesh(
        new THREE.BoxGeometry(0.34, 0.08, 0.34),
        makeMat({ color: 0xffd166, roughness: 0.3 })
      );
      rib.position.y = 0.16;
      g.add(box, rib);
      return g;
    }
    var palette = [0xd90429, 0xffbe0b, 0x4cc9f0, 0xff70a6];
    return new THREE.Mesh(
      new THREE.SphereGeometry(0.11, 14, 14),
      makeMat({
        color: palette[(meshIndex || 0) % palette.length],
        metalness: 0.8,
        roughness: 0.2
      })
    );
  }

  function rebuildCompanions(equippedSet, coupleInitials) {
    clearGroup(companionGroup);
    if (hasItem(equippedSet, 'companion_initials_plaque')) {
      var plaqueGrp = new THREE.Group();
      plaqueGrp.position.set(0.85, 0.24, 1.05);
      plaqueGrp.rotation.y = -0.35;
      var post = new THREE.Mesh(
        new THREE.CylinderGeometry(0.035, 0.04, 0.5, 8),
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
      var board = new THREE.Mesh(
        new THREE.BoxGeometry(0.68, 0.34, 0.06),
        makeMat({ map: new THREE.CanvasTexture(texCanvas), roughness: 0.7 })
      );
      board.position.y = 0.14;
      plaqueGrp.add(post, board);
      companionGroup.add(plaqueGrp);
    }

    if (hasItem(equippedSet, 'companion_xmas_snowman')) {
      var smWrap = new THREE.Group();
      smWrap.position.set(-1.35, 0.0, 0.45);
      loadGlb('/assets/models_3d/snowman.glb', function (m) {
        normalizeModel(m, 0.95);
        smWrap.add(m);
      });
      companionGroup.add(smWrap);
    }
  }

  function rebuildPlacedOrnaments() {
    clearGroup(placedOrnamentGroup);
    animated.swingingItems = [];
    var list = Array.isArray(currentState.placedOrnaments)
      ? currentState.placedOrnaments
      : [];
    list.forEach(function (orn) {
      var mesh = createOrnamentMesh(orn.itemId, orn.meshIndex || 0);
      mesh.position.set(orn.x || 0, orn.y || 1.2, orn.z || 0);
      var s = orn.scale || 1.0;
      mesh.scale.multiplyScalar(s);
      mesh.rotation.y = orn.rotationY || 0;
      mesh.userData = {
        placedInstanceId: orn.instanceId,
        itemId: orn.itemId,
        meshIndex: orn.meshIndex || 0,
        phase: (orn.x || 0) * 2.1
      };
      placedOrnamentGroup.add(mesh);
      if ((orn.itemId || '').indexOf('ornament_') === 0) {
        animated.swingingItems.push(mesh);
      }
    });
  }

  window.updateTreeState = function (payloadJson) {
    var data;
    try {
      data = typeof payloadJson === 'string' ? JSON.parse(payloadJson) : payloadJson;
    } catch (_) {
      return;
    }
    if (!data) return;

    currentState = data;
    var level = data.level || 1;
    var initials = data.coupleInitials || 'A & B';
    var ids = Array.isArray(data.equippedItemIds) ? data.equippedItemIds : [];
    var equippedSet = {};
    ids.forEach(function (id) {
      equippedSet[id] = true;
    });

    var skyId = findFirstMatch(equippedSet, 'sky_', 'sky_serene_morning');
    var groundId = findFirstMatch(equippedSet, 'ground_', 'ground_terracotta');
    var speciesId =
      data.selectedTreeModel ||
      findFirstMatch(equippedSet, 'species_', 'species_young_oak');

    buildSkyLayer(skyId, equippedSet);
    buildGroundLayer(groundId);
    buildTreeMesh(level, speciesId);
    rebuildCompanions(equippedSet, initials);
    rebuildPlacedOrnaments();
  };

  // Raycaster 3D Placement & Drag-and-Drop
  var raycaster = new THREE.Raycaster();
  var placingSpec = null; // { itemId, slot, meshIndex, instanceId? }
  var selectedInstanceId = null;

  function computeHitForNdc(ndcX, ndcY, slot) {
    raycaster.setFromCamera(new THREE.Vector2(ndcX, ndcY), camera);
    if (slot === 'top') {
      return {
        x: 0,
        y: currentTreeTopY,
        z: 0
      };
    }
    if (slot === 'companion') {
      var gHits = raycaster.intersectObjects(groundCollisionMeshes, true);
      if (gHits.length > 0) {
        var gp = gHits[0].point;
        return { x: gp.x, y: Math.max(0, gp.y), z: gp.z };
      }
      return { x: 1.15, y: 0.0, z: 0.85 };
    }
    var tHits = raycaster.intersectObjects(treeCollisionMeshes, true);
    if (tHits.length > 0) {
      var pt = tHits[0].point;
      return { x: pt.x, y: pt.y, z: pt.z };
    }
    return null;
  }

  window.startPlacingItem = function (specJson) {
    try {
      placingSpec = typeof specJson === 'string' ? JSON.parse(specJson) : specJson;
    } catch (_) {
      placingSpec = null;
    }
    controls.enabled = !placingSpec;
    snapMarker.visible = false;
  };

  window.cancelPlacingItem = function () {
    placingSpec = null;
    controls.enabled = true;
    snapMarker.visible = false;
  };

  window.updateDragPointer = function (normX, normY) {
    if (!placingSpec) return;
    var ndcX = normX * 2 - 1;
    var ndcY = -(normY * 2 - 1);
    var hit = computeHitForNdc(ndcX, ndcY, placingSpec.slot);
    if (hit) {
      snapMarker.position.set(hit.x, hit.y, hit.z);
      snapMarker.visible = true;
    } else {
      snapMarker.visible = false;
    }
  };

  window.commitDragPointer = function (normX, normY) {
    if (!placingSpec) return;
    var ndcX = normX * 2 - 1;
    var ndcY = -(normY * 2 - 1);
    var hit = computeHitForNdc(ndcX, ndcY, placingSpec.slot);
    var spec = placingSpec;
    window.cancelPlacingItem();
    if (!hit) return;

    postBridgeMessage({
      type: 'ornamentPlaced',
      ornament: {
        instanceId: spec.instanceId || ('orn_' + Date.now()),
        itemId: spec.itemId,
        meshIndex: spec.meshIndex || 0,
        x: Number(hit.x.toFixed(3)),
        y: Number(hit.y.toFixed(3)),
        z: Number(hit.z.toFixed(3)),
        scale: 1.0,
        rotationY: Number(Math.atan2(hit.x, hit.z).toFixed(3))
      }
    });
  };

  // Direct Canvas Pointer Handling (Tap to place / Tap to select existing ornament)
  var downPos = { x: 0, y: 0 };
  canvas.addEventListener('pointerdown', function (e) {
    downPos = { x: e.clientX, y: e.clientY };
    if (placingSpec) {
      var rect = canvas.getBoundingClientRect();
      window.updateDragPointer(
        (e.clientX - rect.left) / Math.max(rect.width, 1),
        (e.clientY - rect.top) / Math.max(rect.height, 1)
      );
    }
  });

  canvas.addEventListener('pointermove', function (e) {
    if (placingSpec) {
      var rect = canvas.getBoundingClientRect();
      window.updateDragPointer(
        (e.clientX - rect.left) / Math.max(rect.width, 1),
        (e.clientY - rect.top) / Math.max(rect.height, 1)
      );
    }
  });

  canvas.addEventListener('pointerup', function (e) {
    var rect = canvas.getBoundingClientRect();
    var nx = (e.clientX - rect.left) / Math.max(rect.width, 1);
    var ny = (e.clientY - rect.top) / Math.max(rect.height, 1);

    if (placingSpec) {
      window.commitDragPointer(nx, ny);
      return;
    }

    var moved = Math.hypot(e.clientX - downPos.x, e.clientY - downPos.y);
    if (moved < 8) {
      // Check if user tapped an existing placed ornament
      var ndcX = nx * 2 - 1;
      var ndcY = -(ny * 2 - 1);
      raycaster.setFromCamera(new THREE.Vector2(ndcX, ndcY), camera);
      var hits = raycaster.intersectObjects(placedOrnamentGroup.children, true);
      if (hits.length > 0) {
        var obj = hits[0].object;
        while (obj && !obj.userData.placedInstanceId && obj.parent) {
          obj = obj.parent;
        }
        if (obj && obj.userData && obj.userData.placedInstanceId) {
          selectedInstanceId = obj.userData.placedInstanceId;
          selectionRing.position.copy(obj.position);
          selectionRing.visible = true;
          postBridgeMessage({
            type: 'ornamentSelected',
            instanceId: obj.userData.placedInstanceId,
            itemId: obj.userData.itemId
          });
          return;
        }
      }
      selectedInstanceId = null;
      selectionRing.visible = false;
      animated.swayImpulse = 1.0;
    }
  });

  window.addEventListener('resize', function () {
    var w = Math.max(window.innerWidth, 1);
    var h = Math.max(window.innerHeight, 1);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
    renderer.setSize(w, h, false);
  });

  var lastTime = performance.now();
  function animate(now) {
    requestAnimationFrame(animate);
    var t = now * 0.001;
    lastTime = now;

    controls.update();

    animated.swayImpulse *= 0.93;
    var swayAmp = 0.012 + animated.swayImpulse * 0.045;
    canopySwayGroup.rotation.z = Math.sin(t * 1.4) * swayAmp;
    canopySwayGroup.rotation.x = Math.cos(t * 1.1) * swayAmp * 0.6;

    for (var sw = 0; sw < animated.swingingItems.length; sw++) {
      var item = animated.swingingItems[sw];
      item.rotation.z = Math.sin(t * 1.8 + (item.userData.phase || 0)) * 0.1;
    }

    for (var au = 0; au < animated.auroraMeshes.length; au++) {
      var am = animated.auroraMeshes[au];
      var posAttr = am.geometry.attributes.position;
      var base = am.userData.basePositions;
      for (var vi = 0; vi < posAttr.count; vi++) {
        posAttr.setZ(vi, Math.sin(base[vi * 3] * 0.45 + t * 1.4 + am.userData.phase) * 0.65);
      }
      posAttr.needsUpdate = true;
    }

    for (var ss = 0; ss < animated.shootingStars.length; ss++) {
      var st = animated.shootingStars[ss];
      var cycle = (t * st.userData.speed + st.userData.offset) % 1;
      st.position.x = -9 + cycle * 18;
      st.position.y = 10 - cycle * 6;
    }

    renderer.render(scene, camera);
  }

  preloadChristmasPack();
  window.updateTreeState(currentState);
  requestAnimationFrame(animate);
})();
