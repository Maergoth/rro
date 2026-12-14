// The producer sends canonical mono WAVs through a single process. Only the
// local studio sources are loaded as code. No archive paths reach this helper.
const fs = require('node:fs');
const path = require('node:path');
const source = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
const clean = Function(source('archive.js') + '\n' + source('cleanup.js') + '\nreturn lightCleanup;')();

function readFully(bytes, offset = 0) {
  while (offset < bytes.length) {
    const count = fs.readSync(0, bytes, offset, bytes.length - offset);
    if (!count) {
      if (!offset) return false;
      throw Error('Truncated input WAV');
    }
    offset += count;
  }
  return true;
}

const header = Buffer.alloc(44);
while (readFully(header)) {
  const size = header.readUInt32LE(40), rate = header.readUInt32LE(24);
  if (rate < 8000 || rate > 96000 || !size || size % 2 || size > 26 * rate)
    throw Error('Invalid input WAV');
  const input = Buffer.alloc(44 + size);
  input.set(header);
  readFully(input, 44);
  const output = clean(input);
  for (let offset = 0; offset < output.length; )
    offset += fs.writeSync(1, output, offset, output.length - offset);
}
