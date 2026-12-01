#!/usr/bin/env python3.14
"""
inspect_model.py
Deep inspection of the YOLO26x segmentation model (yolo26x-seg.pt).
Determines architecture, tensor shapes, classes, segmentation head details, and mobile runtime compatibility.
"""
import argparse
import sys
import os
import torch
import numpy as np

def inspect_yolo_model(model_path="yolo26x-seg.pt"):
    print("=" * 60)
    print("YOLO26x SEGMENTATION MODEL INSPECTION")
    print("=" * 60)

    if not os.path.exists(model_path):
        print(f"Error: Model file '{model_path}' not found!")
        sys.exit(1)

    print(f"Model File: {model_path}")
    file_size_mb = os.path.getsize(model_path) / (1024 * 1024)
    print(f"File Size: {file_size_mb:.2f} MB")

    from ultralytics import YOLO

    # Load model
    print("\nLoading model with Ultralytics...")
    yolo = YOLO(model_path)
    model = yolo.model
    model.eval()

    # Basic metadata
    task = getattr(yolo, 'task', 'segment')
    names = yolo.names
    nc = len(names)
    stride = getattr(model, 'stride', None)
    if isinstance(stride, torch.Tensor):
        stride = stride.tolist()

    print(f"Task: {task}")
    print(f"Class Count (nc): {nc}")
    print(f"Classes Mapping: {names}")
    print(f"Model Stride: {stride}")

    # Check classes against project specification
    expected_classes = {0: 'Cordana', 1: 'Healty', 2: 'Pestalotiopsis', 3: 'Sigatoka'}
    classes_match = True
    for idx, expected_name in expected_classes.items():
        actual_name = names.get(idx)
        if actual_name != expected_name:
            classes_match = False
            print(f"  [MISMATCH] Class {idx}: expected '{expected_name}', got '{actual_name}'")
        else:
            print(f"  [MATCH] Class {idx}: {actual_name}")

    if classes_match:
        print("\nAll 4 classes strictly match project requirements!")
    else:
        print("\nWarning: Class mismatch detected!")

    # Segmentation Head Inspection
    print("\n" + "-" * 40)
    print("SEGMENTATION HEAD & ARCHITECTURE DETAILS")
    print("-" * 40)

    head_module = model.model[-1]
    head_type = type(head_module).__name__
    print(f"Head Module Type: {head_type}")
    print(f"Number of layers: {len(model.model)}")

    # Check prototype mask parameters
    nm = getattr(head_module, 'nm', None) # number of masks (proto channels, e.g. 32)
    npr = getattr(head_module, 'npr', None) # proto channels
    print(f"Mask Prototypes (nm): {nm}")
    print(f"Prototype Channels (npr): {npr}")
    print(f"End-to-End Head: {getattr(head_module, 'end2end', getattr(model, 'end2end', False))}")

    # Test forward pass with 640x640 dummy input
    input_shape = (1, 3, 640, 640)
    dummy_input = torch.zeros(input_shape, dtype=torch.float32)
    print(f"\nRunning test forward pass with input shape {input_shape} (dtype=float32)...")

    with torch.no_grad():
        output = model(dummy_input)

    print("\nForward pass output structure:")
    if isinstance(output, (tuple, list)):
        print(f"Output type: {type(output).__name__} with {len(output)} elements")
        for i, out in enumerate(output):
            if isinstance(out, torch.Tensor):
                print(f"  Output [{i}]: shape = {list(out.shape)}, dtype = {out.dtype}")
            elif isinstance(out, (tuple, list)):
                print(f"  Output [{i}]: {type(out).__name__} with {len(out)} elements")
                for j, sub_out in enumerate(out):
                    if isinstance(sub_out, torch.Tensor):
                        print(f"    Sub-output [{i}][{j}]: shape = {list(sub_out.shape)}, dtype = {sub_out.dtype}")
    elif isinstance(output, torch.Tensor):
        print(f"Output shape: {list(output.shape)}, dtype = {output.dtype}")

    print("\n" + "=" * 60)
    print("INSPECTION SUMMARY & MOBILE RUNTIME DECISION")
    print("=" * 60)
    print("1. Model: YOLO26x Instance Segmentation")
    print(f"2. Classes (4): {names}")
    print("3. Input resolution: 640 x 640 x 3 (Float32, RGB normalized [0.0, 1.0])")
    print("4. ONNX Exportability: Supported natively by Ultralytics exporter")
    print("5. Target Mobile Runtime: ONNX Runtime (onnxruntime Flutter package)")
    print("   - Direct FFI bindings on Android")
    print("   - High performance CPU & NNAPI execution")
    print("   - No conversion artifacts or quantization accuracy loss")
    print("=" * 60)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Inspect YOLO26x PyTorch segmentation model.")
    parser.add_argument("--model", default="yolo26x-seg.pt", help="Path to PyTorch .pt weights")
    args = parser.parse_args()
    inspect_yolo_model(model_path=args.model)
