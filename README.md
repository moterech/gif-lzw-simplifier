# GIF LZW Simplifier

A tool to convert GIF animations to a simplified LZW compression format optimized for FPGA decoding.

## Overview

Standard GIF files use LZW compression that builds an adaptive dictionary of pixel sequences. This tool re-encodes GIFs to use **simplified LZW encoding** where the dictionary is never populated—only individual pixel values and control codes are emitted.

### Benefits

- **Predictable, fixed-length bitstreams** ideal for hardware decoders
- **Minimal FPGA gate count** required for decompression
- **Standards-compliant GIF output** compatible with all GIF decoders
- **Deterministic compression** (same input always produces same output)

### Trade-off

Output GIFs are typically 30-50% larger than standard LZW (no compression), but the simplified structure enables efficient hardware implementation.

## Installation

### Requirements

- Zig 0.13+ ([https://ziglang.org](https://ziglang.org))
- giflib (installed via package manager)
  - macOS: `brew install giflib`
  - Linux: `apt-get install libgif-dev` (Ubuntu/Debian) or `pacman -S giflib` (Arch)
  - Windows: Download from [giflib.sourceforge.net](https://giflib.sourceforge.net)

### Build

```bash
zig build
# Binary location: ./zig-out/bin/anti-lzw-gif
```

## Usage

```bash
./zig-out/bin/gif-lzw-simplify input.gif output.gif [options]

Options:
  --clear-interval N    Insert CLEAR code every N pixels (default: 64)
  --verbose            Print detailed processing information
```

### Examples

```bash
# Simplify with default settings
./zig-out/bin/gif-lzw-simplify animation.gif animation-simplified.gif

# Simplify with custom clear interval (affects determinism vs compression)
./zig-out/bin/gif-lzw-simplify animation.gif animation-simplified.gif --clear-interval 128

# Verbose output for debugging
./zig-out/bin/gif-lzw-simplify animation.gif animation-simplified.gif --verbose
```

## How It Works

### Standard LZW vs Anti-LZW

**Standard LZW** (in normal GIFs):
```
Pixel 0 → Code 0
Pixel 1 → Code 1
See [0,1] before → Code 258 (new dictionary entry)
Pixel 0,1 again → Code 258 (use dictionary)
```

**Anti-LZW** (simplified):
```
Pixel 0 → Code 0
Pixel 1 → Code 1
Pixel 0,1 → Code 0, Code 1 (never add to dictionary)
Clear code (palette_size) at intervals
EOI code (palette_size + 1)
```

### Pipeline

1. **Extract** - Use giflib to decompress original LZW data → pixel indices
2. **Simplify** - Re-encode pixel indices with simplified LZW (no dictionary learning)
3. **Transform** - Copy input GIF binary structure, replace only the LZW image data blocks
4. **Write** - Output standards-compliant GIF with new simplified LZW encoding

### Key Implementation Details

- **Binary copying**: GIF structure is copied byte-for-byte from input (only LZW blocks are replaced)
- **Metadata preservation**: Frame timing, transparency, disposal methods, positioning all preserved
- **Per-frame encoding**: Each frame is independently compressed
- **Code size progression**: Starts at minimum based on palette size, grows as needed (up to 12 bits per GIF spec)
- **Clear code insertion**: Periodically resets to maintain determinism and simplicity

## Architecture

```
src/
├── main.zig              # CLI, argument parsing, pipeline orchestration
├── globals.zig           # C FFI bindings (giflib, stdio)
├── gif_io.zig            # GIF reading (decompressed pixel data extraction)
├── gif_writer.zig        # Binary GIF transformation (structure copy + LZW replacement)
├── lzw.zig               # Simplified LZW encoder (core compression logic)
└── bitstream.zig         # LSB-first bit packing primitives

build.zig                 # Zig build configuration
```

## Testing

### Verification Script

```bash
bash comprehensive_frame_comparison.sh
```

This script:
1. Extracts frames from input and output GIFs using FFmpeg
2. Compares frames pixel-by-pixel using ImageMagick
3. Reports MAE (Mean Absolute Error) for each frame
   - MAE = 0 → Frames are pixel-identical ✅
   - MAE > 0 → Difference detected (investigate)

### Expected Results

For properly functioning conversion, all frames should show MAE = 0 (pixel-identical to input).

## Current Status

### ✅ Implemented

- Simplified LZW re-encoder (single-pixel-only output, no dictionary learning)
- GIF extraction via giflib (decompresses original LZW data)
- Binary GIF transformation (preserves structure, replaces LZW blocks only)
- Command-line interface with argument parsing
- Comprehensive frame verification via external tools
- Support for multiple frames, local/global palettes, transparency

### ⚠️ Known Limitations (First Draft)

- **Stability**: Implementation is functional but not heavily stress-tested
- **Error handling**: Basic error detection; some edge cases may not be handled gracefully
- **Palette handling**: Works but could be more efficient for complex multi-palette GIFs
- **Interlaced frames**: May not work correctly with interlaced GIFs
- **Large files**: Not optimized for very large GIF files (>100MB)

### 🔄 Future Improvements

- [ ] More robust error handling and edge case support
- [ ] Performance optimization for large files
- [ ] Support for additional GIF89a features
- [ ] Comprehensive test suite with diverse GIF formats
- [ ] Documentation for FPGA decoder implementation reference

## Simplified LZW Details

### Code Ranges

For a GIF with **palette_size** colors:
- Codes 0 to (palette_size - 1): Individual pixel values
- Code palette_size: CLEAR code (resets state)
- Code (palette_size + 1): EOI code (end of data)

Example with 256-color palette:
- Codes 0-255: Pixel values
- Code 256: CLEAR
- Code 257: EOI
- **Never emit codes 258 or higher**

Example with 16-color palette:
- Codes 0-15: Pixel values
- Code 16: CLEAR
- Code 17: EOI
- **Never emit codes 18 or higher**

### Code Size Calculation

Minimum code size (in bits) = `ceil(log2(palette_size + 2))`

This ensures we can encode all pixel values plus CLEAR and EOI.

### Clear Interval Effect

- **Default**: Every 64 pixels
- **Lower values** (e.g., 32): More deterministic, smaller code sizes, larger output
- **Higher values** (e.g., 256): Better compression, less deterministic, taller code trees

## License

MIT License - See LICENSE file for details

## References

- **GIF Specification**: [GIF89a](https://www.w3.org/Graphics/GIF/spec-gif89a.txt)
- **LZW Compression**: [Wikipedia LZW](https://en.wikipedia.org/wiki/Lempel%E2%80%93Ziv%E2%80%93Welch)
- **giflib**: [SourceForge](https://giflib.sourceforge.net)
- **Zig Language**: [ziglang.org](https://ziglang.org)

## Contributing

This is a prototype implementation. Bug reports and improvements are welcome.

---

**Status**: Core functionality complete. First draft ready for publication.
