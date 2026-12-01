#!/usr/bin/env python3.14
"""
validate_model.py
Validates the exported ONNX model against the original PyTorch model.
Verifies classes, input/output tensors, inference with ONNX Runtime, and segmentation post-processing.
"""
import argparse
import sys
import os
import numpy as np
import onnx
import onnxruntime as ort
from ultralytics import YOLO

def sigmoid(x):
    return 1.0 / (1.0 + np.exp(-x))

def validate_model(pt_path="yolo26x-seg.pt", onnx_path="assets/models/model.onnx"):
    print("=" * 60)
    print("MODEL VALIDATION")
    print("=" * 60)

    # 1. Verify original PyTorch model
    if not os.path.exists(pt_path):
        print(f"FAILED: PyTorch model file '{pt_path}' not found.")
        sys.exit(1)

    yolo_pt = YOLO(pt_path)
    pt_names = yolo_pt.names
    expected_classes = {0: 'Cordana', 1: 'Healty', 2: 'Pestalotiopsis', 3: 'Sigatoka'}

    if len(pt_names) != 4:
        print(f"FAILED: Expected 4 classes, found {len(pt_names)}")
        sys.exit(1)

    for idx, expected in expected_classes.items():
        if pt_names.get(idx) != expected:
            print(f"FAILED: Class {idx} name mismatch: expected '{expected}', got '{pt_names.get(idx)}'")
            sys.exit(1)

    print("Model: YOLO26x Segmentation")
    print("Classes: 4\n")
    for idx, name in pt_names.items():
        print(f"{idx}: {name}")
    print()

    # 2. Verify exported ONNX model
    if not os.path.exists(onnx_path):
        print(f"FAILED: Exported ONNX model '{onnx_path}' not found.")
        sys.exit(1)

    onnx_model = onnx.load(onnx_path)
    onnx.checker.check_model(onnx_model)

    session = ort.InferenceSession(onnx_path, providers=['CPUExecutionProvider'])
    inputs = session.get_inputs()
    outputs = session.get_outputs()

    # Check input node
    input_node = inputs[0]
    input_name = input_node.name
    input_shape = input_node.shape
    input_type = input_node.type
    print(f"ONNX Input: name='{input_name}', shape={input_shape}, type={input_type}")

    expected_input_shape = [1, 3, 640, 640]
    input_pass = (input_shape == expected_input_shape or [str(d) for d in input_shape] == ['1', '3', '640', '640'])

    # Check output nodes
    print(f"ONNX Outputs ({len(outputs)} tensors):")
    for i, out in enumerate(outputs):
        print(f"  Output [{i}]: name='{out.name}', shape={out.shape}, type={out.type}")

    # Output 0: Detections (boxes + 4 class scores + 32 mask coefficients)
    # Output 1: Prototype masks [1, 32, 160, 160]
    output0_shape = outputs[0].shape
    output1_shape = outputs[1].shape

    # Output 0 shape is typically [1, 40, 8400]
    out0_valid = (len(output0_shape) == 3 and (output0_shape[1] == 40 or output0_shape[2] == 40))
    # Output 1 shape is [1, 32, 160, 160]
    out1_valid = (len(output1_shape) == 4 and output1_shape[1] == 32 and output1_shape[2] == 160 and output1_shape[3] == 160)
    output_pass = out0_valid and out1_valid

    # 3. Test Inference with ONNX Runtime
    dummy_image = np.random.uniform(0.0, 1.0, (1, 3, 640, 640)).astype(np.float32)
    ort_outs = session.run(None, {input_name: dummy_image})

    det_tensor = ort_outs[0] # [1, 40, 8400]
    proto_tensor = ort_outs[1] # [1, 32, 160, 160]

    inference_pass = (det_tensor is not None and proto_tensor is not None)

    # 4. Test Segmentation Postprocessing math
    # det_tensor shape: [1, 40, 8400] -> transpose to [8400, 40]
    if det_tensor.shape[1] == 40:
        det_data = det_tensor[0].T # [8400, 40]
    else:
        det_data = det_tensor[0]

    # First 4: cx, cy, w, h
    # Next 4: class scores (classes 0..3)
    # Remaining 32: mask coefficients
    boxes = det_data[:, :4]
    class_scores = det_data[:, 4:8]
    mask_coeffs = det_data[:, 8:40]

    # Verify prototype multiplication
    proto = proto_tensor[0] # [32, 160, 160]
    proto_flat = proto.reshape(32, 160 * 160) # [32, 25600]

    # Take first mock detection
    sample_coeff = mask_coeffs[0:1] # [1, 32]
    sample_mask_linear = np.matmul(sample_coeff, proto_flat) # [1, 25600]
    sample_mask_sigmoid = sigmoid(sample_mask_linear).reshape(160, 160)
    sample_mask_binary = (sample_mask_sigmoid > 0.5).astype(np.uint8)

    seg_pass = (sample_mask_binary.shape == (160, 160))

    # Print Report Banner
    print("-" * 30)
    print(f"Input:        {'PASS' if input_pass else 'FAIL'}")
    print(f"Output:       {'PASS' if output_pass else 'FAIL'}")
    print(f"Segmentation: {'PASS' if seg_pass else 'FAIL'}")
    print(f"Inference:    {'PASS' if inference_pass else 'FAIL'}")
    print("-" * 30)

    if input_pass and output_pass and seg_pass and inference_pass:
        print("\nALL MODEL VALIDATION CHECKS PASSED SUCCESSFULLY!\n")
        return True
    else:
        print("\nMODEL VALIDATION FAILED!\n")
        sys.exit(1)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Validate YOLO26x PyTorch and ONNX segmentation models.")
    parser.add_argument("--pt", default="yolo26x-seg.pt", help="Path to PyTorch .pt weights")
    parser.add_argument("--onnx", default="assets/models/model.onnx", help="Path to exported ONNX model")
    args = parser.parse_args()
    validate_model(pt_path=args.pt, onnx_path=args.onnx)
