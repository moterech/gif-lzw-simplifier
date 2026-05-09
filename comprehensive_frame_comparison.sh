#!/bin/bash

test_gif_files=(
  "test_2frame.gif"
  "test_4color.gif"
  "test_solid_red.gif"
)

echo "=== COMPREHENSIVE FRAME VERIFICATION ==="
echo ""

for input_gif in "${test_gif_files[@]}"; do
  if [ ! -f "$input_gif" ]; then
    echo "Skipping $input_gif (not found)"
    continue
  fi
  
  output_gif="${input_gif%.gif}_out.gif"
  
  echo "Testing: $input_gif"
  
  # Get frame count
  frame_count=$(identify "$input_gif" 2>/dev/null | wc -l)
  echo "  Frames in input: $frame_count"
  
  # Extract input frames
  rm -rf /tmp/input_check && mkdir /tmp/input_check
  ffmpeg -i "$input_gif" /tmp/input_check/frame_%d.png 2>&1 | grep -E "^\[gif|frame=" | tail -1
  
  # Process and extract output frames
  rm -rf /tmp/output_check && mkdir /tmp/output_check
  ffmpeg -i "$output_gif" /tmp/output_check/frame_%d.png 2>&1 | grep -E "^\[gif|frame=" | tail -1
  
  # Compare each frame
  input_frame_count=$(ls /tmp/input_check/frame_*.png 2>/dev/null | wc -l)
  output_frame_count=$(ls /tmp/output_check/frame_*.png 2>/dev/null | wc -l)
  
  echo "  Input extracted: $input_frame_count frames"
  echo "  Output extracted: $output_frame_count frames"
  
  if [ "$input_frame_count" -eq "$output_frame_count" ] && [ "$input_frame_count" -gt 0 ]; then
    all_match=true
    for ((i=1; i<=input_frame_count; i++)); do
      mae=$(compare -metric MAE /tmp/input_check/frame_${i}.png /tmp/output_check/frame_${i}.png null: 2>&1 | awk '{print $1}')
      if [ "$mae" = "0" ]; then
        echo "  Frame $i: ✓ IDENTICAL (MAE=0)"
      else
        echo "  Frame $i: ✗ DIFFERENT (MAE=$mae)"
        all_match=false
      fi
    done
    
    if [ "$all_match" = true ]; then
      echo "  RESULT: ✓ ALL FRAMES IDENTICAL"
    else
      echo "  RESULT: ✗ SOME FRAMES DIFFER"
    fi
  else
    echo "  RESULT: ✗ FRAME COUNT MISMATCH"
  fi
  
  echo ""
done

echo "=== END OF VERIFICATION ==="
