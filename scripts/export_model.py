#!/usr/bin/env python3.14
"""
export_model.py
Exports yolo26x-seg.pt to ONNX format optimized for mobile execution on Android with ONNX Runtime.
Saves exported model to assets/models/model.onnx
"""
import argparse
import os
import shutil
import sys
from ultralytics import YOLO


def export_model(weights_path="yolo26x-seg.pt", output_dir="assets/models"):
    print("=" * 60)
    print("EXPORTING YOLO26x SEGMENTATION MODEL TO ONNX")
    print("=" * 60)

    if not os.path.exists(weights_path):
        print(f"Error: Weights file '{weights_path}' does not exist!")
        sys.exit(1)

    os.makedirs(output_dir, exist_ok=True)
    target_onnx = os.path.join(output_dir, "model.onnx")

    print(f"Loading weights: {weights_path}")
    model = YOLO(weights_path)

    print("Initiating ONNX export with imgsz=640, opset=17, simplify=True...")
    exported_path = model.export(
        format="onnx",
        imgsz=640,
        opset=17,
        simplify=True,
        dynamic=False,
    )

    print(f"Model exported by Ultralytics to: {exported_path}")

    shutil.copyfile(exported_path, target_onnx)
    print(f"Successfully copied exported model to target location: {target_onnx}")

    onnx_size_mb = os.path.getsize(target_onnx) / (1024 * 1024)
    print(f"Exported ONNX file size: {onnx_size_mb:.2f} MB")
    print("=" * 60)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Export YOLO26x segmentation weights to ONNX.")
    parser.add_argument("--weights", default="yolo26x-seg.pt", help="Path to trained .pt weights")
    parser.add_argument("--output-dir", default="assets/models", help="Output directory for model.onnx")
    args = parser.parse_args()
    export_model(weights_path=args.weights, output_dir=args.output_dir)
