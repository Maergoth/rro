// Segment endpoints must stay exactly at +/-0.5. The construction grid
// rotates around the midpoint of each edge at floor height.
const finishes = {
  // wall, skirting, frame, highlight
  "painted-plaster": ["#e5d4b9", "#4e7568", "walnut", "#f4e8cb"],
  "subway-tile": ["#768c8c", "#266367", "#254d50", "#99d4ca"],
  "exposed-brick": ["#6f5347", "#80503a", "#522f25", "#d39262"],
  "oak-panel": ["oak", "walnut", "walnut", "brass"],
  "glass-partition": ["glass", "#293e48", "#17343b", "chrome"],
  "stainless-kitchen": ["steel", "iron", "iron", "chrome"],
};
const signs = [-1, 1];
const height = 4.25;

export function building(s) {
  const { kind, wall, box, rod } = s;
  if (!["solid", "door", "arch", "service-door", "window"].includes(kind) || !Object.hasOwn(finishes, wall)) {
    throw new Error(`Unknown wall ${wall} / ${kind}`);
  }
  const [fill, skirt, frame, edge] = finishes[wall];
  const brick = wall === "exposed-brick", tiled = wall === "subway-tile";
  const oak = wall === "oak-panel", glass = wall === "glass-partition";
  const steel = wall === "stainless-kitchen";
  const solid = kind === "solid", arch = kind === "arch", window = kind === "window";
  const spring = 3.206, radius = .442, lintel = arch ? 3.7 : 3.68;
  const start = solid ? 0 : lintel;
  const bar = (z, h, depth, color) => box(0, 0, z, 1, depth, h, color, .002);
  const skins = (x, z, w, h, color, inset = .066, depth = .016, bevel = .004) => {
    for (const a of signs) box(x, a * inset, z, w, depth, h, color, bevel);
  };

  // Running bond is periodic across an entire row of independently rotated
  // segments. Half bricks at the ends of odd courses meet in the next cell.
  function masonry() {
    const palette = brick
      ? ["#ae5838", "#b96443", "#92503b", "#b45f42", "#995139", "#c4734d"]
      : ["#edeae2", "#f7f6f0", "#dbe5df", "#e8ece9", "#f1eee5", "#eee9df"];
    const count = brick ? 18 : 16, step = 4 / count;
    for (let row = 0; row < count; row++) {
      const top = .135 + (row + 1) * step;
      const base = window && top < 1.55 ? top - step : Math.max(start, top - step);
      if (top - base <= .04) continue;
      const widths = row % 2 ? [.25, .5, .25] : [.5, .5];
      let x = -.5;
      for (const [index, w] of widths.entries()) {
        const shade = (row * 7 + (index % 2) * 3 + Math.floor(row / 3)) % palette.length;
        const color = tiled && [4, 13].includes(row) ? (index % 2 ? edge : skirt) : palette[shade];
        const gap = brick ? .022 : .014;
        skins(x + w / 2, (top + base) / 2, w - gap, top - base - gap, color, .068, .019, .007);
        x += w;
      }
    }
  }

  // The window interrupts the upper field only. Keep both faces of the
  // lower panel, chair rail and base moulding aligned with the next bay.
  function plasterPanel() {
    bar(.725, 1.138, .135, skirt);
    skins(0, .717, .826, .864, "#34554d");
    skins(0, .717, .769, .802, "#709783", .077, .013);
    bar(1.329, .131, .179, frame);
    bar(1.387, .036, .18, edge);
  }
  function oakPanel(z, h) {
    skins(0, z, .834, h, frame);
    skins(0, z, .768, h - .078, "oak", .074, .014);
    skins(0, z, .656, h - .197, "#985d35", .081, .011);
  }
  function oakRail() {
    bar(1.363, .115, .175, frame);
    bar(1.413, .029, .18, edge);
  }
  function plinth() {
    bar(.082, .164, .17, skirt);
    bar(.159, .032, .176, frame);
  }
  function steelKick() {
    bar(.335, .323, .144, "#77838e");
    bar(.559, .057, .164, edge);
  }
  function solidFace() {
    if (oak) {
      oakPanel(.72, .985);
      oakPanel(2.73, 2.483);
      oakRail();
    } else if (glass) {
      // Opaque teal glazing with reflected ceiling strips and a frost band.
      for (const a of signs) {
        box(a * .473, 0, 2.116, .054, .151, 4.126, frame, .006);
        skins(a * .445, 2.11, .013, 3.932, edge, .076, .009);
      }
      for (const z of [1.138, 2.988]) {
        skins(-.249, z, .06, 1.563, "#467d89");
        skins(-.183, z, .016, 1.563, "#86bac1");
        skins(.314, z + .074, .047, 1.293, "#3d6872");
      }
      bar(2.039, .075, .173, frame);
      for (const z of [1.704, 1.843]) skins(0, z, .883, .07, "#9ac3c4", .071, .012);
    } else if (steel) {
      for (const a of signs) {
        skins(a * .465, 2.11, .022, 3.996, frame);
        for (const z of [.226, 1.296, 2.465, 3.903]) {
          rod(a * .381, -.08, z, a * .381, .08, z, .03, "iron");
        }
      }
      steelKick();
      bar(1.653, .147, .174, frame);
      bar(1.673, .04, .177, edge);
      for (let i = 0; i < 5; i++) {
        skins(0, 3.145 + i * .116, .68, .061, frame);
        skins(0, 3.167 + i * .116, .711, .032, edge, .079);
      }
    } else if (!brick && !tiled) {
      plasterPanel();
      bar(3.925, .071, .16, edge);
    }
    plinth();
  }

  function pillars(h) {
    for (const a of signs) {
      box(a * radius, 0, h / 2, .116, .144, h, frame, .005);
      box(a * .398, 0, h / 2, .026, .163, h, edge, .004);
      box(a * .436, 0, .146, .128, .177, .292, skirt, .005);
      box(a * .436, 0, .309, .128, .18, .041, edge, .004);
      if (brick || tiled) {
        // The steel guard covers three courses on each face. Both surfaces
        // sit 42 mm from the wall center, so omit the masonry behind it.
        const first = kind === "service-door" ? 4 : 1;
        for (let i = first; i < 11; i++) skins(a * .454, .207 + i * .264, .083, .239, brick ? "#ab613f" : "#e1eee8", .076);
      }
      if (oak || glass) skins(a * .456, h * .5, .014, h - .828, edge, .077, .012);
    }
  }

  function doorway(service) {
    pillars(lintel);
    // Two jambs, a recessed threshold, hinges, strike and transom. Leave
    // the opening itself clear so traversal reads identically from either side.
    bar(.014, .028, .173, edge);
    bar(lintel - .076, .16, .173, frame);
    bar(lintel - .154, .041, .179, edge);
    if (!brick && !tiled) {
      skins(0, 3.909, .921, .361, frame, .067);
      skins(0, 3.909, .847, .275, glass || steel ? "glass" : fill, .077);
      if (oak || glass) for (const a of signs) skins(a * .163, 3.909, .025, .277, edge, .084, .01);
    }
    if (service) {
      // The service passage is traversable. Guard plates, bumper rails
      // and a task light distinguish it from a guest doorway in either view.
      const safety = "#f2ac35";
      for (const a of signs) {
        box(a * .433, 0, .732, .134, .168, .814, "steel", .006);
        box(a * .412, 0, 1.663, .111, .178, .213, "iron", .006);
        box(a * .412, 0, 1.663, .114, .18, .052, safety, .006);
        for (let k = 0; k < 3; k++) {
          box(a * .436, 0, 3.419 - .171 * k, .128, .18, .077, safety, .005);
        }
      }
      box(0, 0, 3.575, .877, .18, .123, "steel", .005);
      box(0, 0, 3.474, .652, .169, .091, "glow", .009);
      for (let k = -2; k <= 2; k++) box(k * .157, 0, .038, .08, .159, .013, safety, .004);
      return;
    }
    for (const z of [.518, 1.77, 3.077]) {
      box(-.397, 0, z, .068, .179, .181, steel ? "chrome" : "brass", .009);
      box(-.378, 0, z, .034, .18, .047, frame, .005);
    }
    box(.414, 0, 1.745, .108, .173, .331, edge, .007);
    box(.375, 0, 1.743, .034, .179, .112, frame, .005);
  }

  function windowBay() {
    const sill = 1.512, z = (lintel + sill) / 2;
    bar(sill / 2, sill, .12, fill);
    plinth();
    if (oak) {
      oakPanel(.72, .985);
      oakRail();
    } else if (steel) {
      steelKick();
      for (const a of signs) {
        skins(a * .465, .77, .022, 1.31, frame);
        for (const level of [.226, 1.296]) rod(a * .381, -.08, level, a * .381, .08, level, .03, "iron");
      }
    } else if (glass) {
      skins(0, .777, .867, 1.014, frame);
      skins(0, .777, .773, .932, fill, .074, .012);
    } else if (!brick && !tiled) {
      plasterPanel();
    }
    // Open pane centers keep the view through the wall. The sill and
    // lower wall remain visible to indicate that the cell edge blocks paths.
    for (const a of signs) {
      box(a * .452, 0, z, .096, .147, lintel - sill, frame, .005);
      box(a * .405, 0, z, .037, .16, lintel - sill, edge, .004);
    }
    bar(sill, .165, .18, frame);
    bar(sill + .077, .045, .178, edge);
    bar(lintel - .067, .142, .176, frame);
    bar(lintel - .14, .03, .177, edge);
    box(0, 0, 3.088, .898, .108, .078, frame, .006);
    box(0, 0, 3.088, .894, .117, .029, edge, .005);
    if (steel || glass) {
      box(0, 0, 3.353, .81, .059, .455, "glass", .004);
      skins(0, 3.387, .777, .041, "#6696a3", .034, .011);
    } else {
      box(0, 0, z, .051, .078, lintel - sill, frame, .004);
      box(0, 0, 2.282, .898, .082, .056, frame, .006);
    }
  }

  function archway() {
    pillars(spring);
    // A semicircular inner edge built from tangent pieces. The spandrels
    // reach the lintel without filling in the passage below the curve.
    const slices = 32;
    for (let i = 0; i < slices; i++) {
      const x = (i + .5) / slices - .5;
      const z = spring + Math.sqrt(Math.max(0, radius ** 2 - x ** 2));
      box(x, 0, (z + lintel) / 2, 1 / slices, .119, lintel - z, fill, 0);
    }
    const blocks = 15, step = Math.PI / blocks;
    for (let i = 0; i < blocks; i++) {
      const theta = (i - 7) * step;
      const x = radius * Math.sin(theta), z = spring + radius * Math.cos(theta);
      const face = brick ? (i % 2 === 0 ? "#c37657" : "#a4563b") : tiled ? "#d7ece5" : frame;
      box(x, 0, z, .104, .154, .109, face, .007, 0, 0, theta);
      box(x * .875, 0, spring + (z - spring) * .875, .092, .174, .028, edge, .006, 0, 0, theta);
    }
    box(0, 0, spring + radius, .123, .18, .218, edge, .008);
    for (const a of signs) box(a * .431, 0, spring, .138, .18, .112, edge, .01);
  }

  bar((start + height) / 2, height - start, .12, fill);
  if (brick || tiled) masonry();
  if (solid) solidFace();
  else if (arch) archway();
  else if (window) windowBay();
  else doorway(kind === "service-door");
  bar(4.171, .158, .164, frame);
  bar(4.128, .036, .178, edge);
}

// Floor-mounted utility points fit a single cell. Service controls face -Y.
export function utility(s) {
  const { utility: id, box, cyl, ball, rod } = s;
  const frame = "#26393e", silver = "chrome", blue = "#248fbc", amber = "#e59030";
  const plate = (w, d) => {
    box(0, 0, .056, w, d, .112, frame, .025);
    box(0, 0, .114, w - .057, d - .052, .053, "steel", .021);
    for (const a of signs) for (const b of signs) {
      cyl(a * (w / 2 - .096), b * (d / 2 - .096), .145, .037, .029, frame);
    }
  };
  if (id === "drain") {
    plate(.951, .951);
    cyl(0, 0, .147, .391, .062, silver);
    cyl(0, 0, .178, .33, .036, frame);
    for (let i = 0; i < 12; i++) {
      const theta = i * Math.PI / 6;
      box(Math.cos(theta) * .213, Math.sin(theta) * .213, .196,
        .247, .037, .036, "steel", .012, theta);
    }
    cyl(0, 0, .202, .119, .046, silver);
    cyl(0, 0, .233, .048, .023, frame);
    return;
  }
  if (id === "water") {
    plate(.938, .853);
    box(0, -.113, .199, .724, .428, .131, silver, .052);
    box(0, -.113, .263, .634, .336, .017, "#2a6479", .008);
    cyl(0, -.139, .281, .073, .025, frame);
    for (const a of signs) {
      const x = a * .256;
      cyl(x, .225, .45, .061, .621, silver);
      cyl(x, .225, .256, .084, .139, a < 0 ? "red" : blue);
      box(x, .225, .781, .233, .074, .062, a < 0 ? "red" : blue);
    }
    rod(-.256, .225, .626, .256, .225, .626, .072, "brass");
    cyl(0, .225, .805, .057, .416, silver);
    for (let i = 0; i < 8; i++) {
      const a = i * Math.PI / 8, b = (i + 1) * Math.PI / 8;
      rod(0, .043 + .182 * Math.cos(a), 1 + .182 * Math.sin(a),
        0, .043 + .182 * Math.cos(b), 1 + .182 * Math.sin(b), .057, silver);
    }
    cyl(0, -.139, .925, .076, .168, frame);
    cyl(0, -.139, .874, .082, .034, blue);
    return;
  }
  if (id === "ventilation") {
    plate(.951, .822);
    box(0, 0, .598, .888, .524, .925, "steel", .056);
    for (const a of signs) {
      box(a * .441, 0, .618, .027, .395, .756, frame, .01);
      for (let i = 0; i < 6; i++) box(a * .459, 0, .329 + i * .112, .032, .37, .054, "steel", .012);
    }
    rod(0, .298, .619, 0, -.309, .619, .388, frame);
    for (let i = 0; i < 6; i++) {
      const theta = i * Math.PI / 3;
      ball(.215 * Math.cos(theta), -.315, .619 + .215 * Math.sin(theta),
        .158, .03, .076, "#9ec5c9", 0, 0, .426 - theta);
    }
    rod(0, -.337, .619, 0, -.386, .619, .089, silver);
    for (let i = -2; i <= 2; i++) {
      const x = i * .129, h = Math.sqrt(.363 ** 2 - x ** 2);
      rod(x, -.399, .619 - h, x, -.399, .619 + h, .015, silver);
    }
    for (let i = -2; i <= 2; i++) box(0, i * .076, 1.062, .651, .038, .027, frame, .012);
    return;
  }
  if (id === "gas") {
    plate(.967, .674);
    for (const a of signs) {
      const x = a * .344;
      cyl(x, 0, .439, .063, .629, "copper");
      cyl(x, 0, .261, .092, .128, amber);
      ball(x, 0, .742, .066, .066, .067, "copper");
      rod(x, 0, .742, 0, 0, .742, .062, "copper");
    }
    box(0, 0, .602, .523, .374, .647, amber, .054);
    box(0, .181, .631, .361, .061, .428, "brass");
    rod(0, -.17, .671, 0, -.243, .671, .211, frame);
    rod(0, -.245, .671, 0, -.267, .671, .168, "cream");
    rod(0, -.28, .671, .084, -.28, .753, .018, "red");
    rod(0, -.276, .671, 0, -.312, .671, .031, frame);
    cyl(0, 0, .973, .081, .143, "brass");
    box(0, 0, 1.065, .436, .103, .084, "red", .026, .318);
    return;
  }
  if (id !== "power") throw new Error(`Unknown utility ${id}`);
  plate(.853, .635);
  for (const a of signs) {
    cyl(a * .175, .04, .27, .072, .277, frame);
    cyl(a * .175, .04, .22, .087, .076, amber);
  }
  box(0, .038, .796, .71, .403, .89, frame, .068);
  box(0, -.173, .796, .632, .073, .813, "steel");
  box(0, -.213, .902, .496, .061, .387, "#101e26");
  box(0, -.238, .946, .392, .031, .169, "glass");
  for (let i = 0; i < 4; i++) box(-.144 + i * .092, -.263, .961, .059, .023, .039 + i * .022, "led", .009);
  for (const a of signs) {
    box(a * .134, -.22, .558, .173, .067, .215, frame);
    box(a * .134, -.298, .562, .125, .147, .081, a > 0 ? "red" : amber, .015, 0, a * .352);
    box(a * .345, .038, .813, .036, .282, .108, amber, .014);
  }
  for (let i = 0; i < 4; i++) box(0, .24, .557 + i * .147, .48, .044, .055, "steel", .017);
}
