import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { crc32, inflateSync } from "node:zlib";

// The art contract is deliberately narrower than arbitrary PNG: RGBA8, no
// interlacing. Check CRCs before decoding, and bound the decompressed size.
function decodePNG(bytes) {
  assert.equal(bytes.subarray(0, 8).toString("hex"), "89504e470d0a1a0a", "bad PNG signature");
  const data = [];
  let width, height, ended = false, previousType;
  for (let pos = 8; pos < bytes.length;) {
    const length = bytes.readUInt32BE(pos);
    const type = bytes.toString("latin1", pos + 4, pos + 8);
    const end = pos + 8 + length;
    assert.ok(end + 4 <= bytes.length && !ended, "truncated chunk or trailing data");
    assert.equal(crc32(bytes.subarray(pos + 4, end)), bytes.readUInt32BE(end), `bad ${type} CRC`);
    const chunk = bytes.subarray(pos + 8, end);
    if (type === "IHDR") {
      assert.ok(pos === 8 && length === 13, "invalid IHDR");
      width = chunk.readUInt32BE(0);
      height = chunk.readUInt32BE(4);
      assert.ok(width > 0 && height > 0 && width <= 768 && height <= 768, `invalid size ${width}×${height}`);
      assert.equal(chunk.subarray(8).toString("hex"), "0806000000", "expected non-interlaced RGBA8");
    } else if (type === "IDAT") {
      assert.ok(!data.length || previousType === "IDAT", "non-consecutive IDAT chunks");
      data.push(chunk);
    } else if (type === "IEND") {
      assert.equal(length, 0, "invalid IEND");
      ended = true;
    } else assert.ok(type === "PLTE" || /^[a-z]/.test(type), `unsupported critical chunk ${type}`);
    previousType = type;
    pos = end + 4;
  }
  assert.ok(width && data.length && ended, "incomplete PNG");
  const stride = width * 4;
  const size = (stride + 1) * height;
  const packed = Buffer.concat(data);
  const { buffer: filtered, engine } = inflateSync(packed, { info: true, maxOutputLength: size });
  assert.equal(engine.bytesWritten, packed.length, "trailing data in IDAT");
  assert.equal(filtered.length, size, "unexpected PNG scanline length");
  const rgba = Buffer.alloc(stride * height);
  let src = 0, dst = 0;
  for (let y = 0; y < height; y++) {
    const filter = filtered[src++];
    assert.ok(filter <= 4, `invalid filter ${filter}`);
    for (let i = 0; i < stride; i++, dst++) {
      const left = i >= 4 ? rgba[dst - 4] : 0;
      const up = y ? rgba[dst - stride] : 0;
      const diagonal = y && i >= 4 ? rgba[dst - stride - 4] : 0;
      let prediction = 0;
      if (filter === 1) prediction = left;
      if (filter === 2) prediction = up;
      if (filter === 3) prediction = (left + up) >> 1;
      if (filter === 4) {
        const p = left + up - diagonal;
        const a = Math.abs(p - left), b = Math.abs(p - up), c = Math.abs(p - diagonal);
        prediction = a <= b && a <= c ? left : b <= c ? up : diagonal;
      }
      rgba[dst] = filtered[src++] + prediction;
    }
  }
  return { width, height, rgba };
}

export function inspectPNG(bytes, { floor = false } = {}) {
  const { width, height, rgba } = decodePNG(bytes);
  let x = width, y = height, right = -1, bottom = -1;
  for (let row = 0; row < height; row++) {
    for (let col = 0; col < width; col++) {
      const i = (row * width + col) * 4;
      if (rgba[i + 3] === 0) {
        rgba.writeUInt32LE(0, i); // Ignore hidden RGB in the duplicate check.
        continue;
      }
      x = Math.min(x, col);
      y = Math.min(y, row);
      right = Math.max(right, col);
      bottom = Math.max(bottom, row);
    }
  }
  assert.ok(right >= 0, "empty sprite");
  if (floor) {
    // A seamless diamond reaches the middle of each edge. Its four corners remain clear.
    for (const index of [0, width - 1, width * (height - 1), width * height - 1]) {
      assert.equal(rgba[index * 4 + 3], 0, "floor corner is not transparent");
    }
    // Adjacent cells translate by (+64,+32) and (-64,+32). Check all pixels
    // against the same diamond so even mixed finishes meet at integer zoom.
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
      const inside = Math.abs(x + .5 - width / 2) / width + Math.abs(y + .5 - height / 2) / height < .5;
      assert.equal(rgba[(y * width + x) * 4 + 3], inside ? 255 : 0, "floor has a gap or overlap");
    }
  } else {
    assert.ok(x > 0 && y > 0 && right < width - 1 && bottom < height - 1, "missing clear margin");
  }
  const alphaBounds = { x, y, width: right - x + 1, height: bottom - y + 1 };
  // Compare visible pixels independently of compression, metadata and padding.
  const hash = createHash("sha256").update(`${alphaBounds.width}x${alphaBounds.height}:`);
  for (let row = y; row <= bottom; row++) {
    hash.update(rgba.subarray((row * width + x) * 4, (row * width + right + 1) * 4));
  }
  const pixelHash = hash.digest("hex");
  return { width, height, alphaBounds, pixelHash, sha256: createHash("sha256").update(bytes).digest("hex") };
}
