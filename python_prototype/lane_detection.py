"""Lane Segmentation (U-Net ResNet34) & COCO Vehicle Detection for MargaRaksa.

Uses:
1. `lane_unet_int8.onnx` (95.1% TuSimple accuracy): pixel-by-pixel lane
   segmentation (ego-left & ego-right + outer lanes), recovering smooth curves
   across solid lines, dashed centerlines, shadows, and sharp turns.
2. `ssd_mobilenet_v1_coco.onnx`: real-time vehicle detection (`Car`, `Truck`,
   `Bus`, `Motorcycle`).

Usage:
    python3 lane_detection.py --source ../assets/jalan.webm
    python3 lane_detection.py --source 0
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path
from typing import Optional, Tuple

import cv2
import numpy as np
import onnxruntime as ort


COCO_VEHICLE_CLASSES = {
    2: "Bicycle",
    3: "Car",
    4: "Motorcycle",
    6: "Bus",
    8: "Truck",
}

MODELS_DIR = Path(__file__).resolve().parent / "models"
LANE_ONNX_PATH = MODELS_DIR / "lane_unet_int8.onnx"
COCO_ONNX_PATH = MODELS_DIR / "ssd_mobilenet_v1_coco.onnx"


@dataclass
class DetectedVehicle:
    label: str
    confidence: float
    box: Tuple[int, int, int, int]
    proximity: str  # "SAFE" | "CLOSE"


@dataclass
class LaneResult:
    status: str  # "NORMAL" | "WARNING_LEFT" | "WARNING_RIGHT" | "NO_LANE"
    offset_ratio: float
    vehicles: list[DetectedVehicle]


class LaneDepartureDetector:
    _IN_W = 512
    _IN_H = 288

    def __init__(self, departure_threshold: float = 0.25) -> None:
        self.departure_threshold = departure_threshold
        self._lane_sess = ort.InferenceSession(str(LANE_ONNX_PATH))
        self._lane_in = self._lane_sess.get_inputs()[0].name

        self._coco_sess = None
        self._coco_in = None
        if COCO_ONNX_PATH.exists():
            self._coco_sess = ort.InferenceSession(str(COCO_ONNX_PATH))
            self._coco_in = self._coco_sess.get_inputs()[0].name

    def process_frame(self, frame: np.ndarray) -> Tuple[np.ndarray, LaneResult]:
        h, w = frame.shape[:2]
        output = frame.copy()

        # 1. Pixel-level lane segmentation ([1, 3, 288, 512] float32 RGB in [0, 1])
        resized = cv2.resize(frame, (self._IN_W, self._IN_H), interpolation=cv2.INTER_LINEAR)
        rgb = cv2.cvtColor(resized, cv2.COLOR_BGR2RGB).astype(np.float32) / 255.0
        nchw = np.transpose(rgb, (2, 0, 1))[None, ...]  # (1, 3, 288, 512)

        probs = self._lane_sess.run(None, {self._lane_in: nchw})[0][0]  # (5, 288, 512)
        # Classes: 0=bg, 1=outer-left, 2=ego-left, 3=ego-right, 4=outer-right
        ego_left_curve = self._extract_lane_curve(probs[2], w, h)
        ego_right_curve = self._extract_lane_curve(probs[3], w, h)
        outer_left_curve = self._extract_lane_curve(probs[1], w, h)
        outer_right_curve = self._extract_lane_curve(probs[4], w, h)

        # Fallback to outer lane if ego slot missed
        left_curve = ego_left_curve if ego_left_curve is not None else outer_left_curve
        right_curve = ego_right_curve if ego_right_curve is not None else outer_right_curve

        status = "NO_LANE"
        offset_ratio = 0.0
        if left_curve is not None and right_curve is not None:
            lane_center_x = (left_curve[-1][0] + right_curve[-1][0]) / 2.0
            lane_width = max(float(right_curve[-1][0] - left_curve[-1][0]), w * 0.15)
            car_center_x = w * 0.50
            offset_ratio = float(
                np.clip((car_center_x - lane_center_x) / (lane_width / 2.0), -1.0, 1.0)
            )
            if offset_ratio > self.departure_threshold:
                status = "WARNING_RIGHT"
            elif offset_ratio < -self.departure_threshold:
                status = "WARNING_LEFT"
            else:
                status = "NORMAL"

            poly = np.vstack([left_curve, right_curve[::-1]]).astype(np.int32)
            overlay = output.copy()
            color = (57, 206, 166) if status == "NORMAL" else (68, 181, 242)
            cv2.fillPoly(overlay, [poly], color)
            cv2.addWeighted(overlay, 0.24, output, 0.76, 0, output)
            cv2.polylines(output, [left_curve.reshape(-1, 1, 2)], False, color, 4, cv2.LINE_AA)
            cv2.polylines(output, [right_curve.reshape(-1, 1, 2)], False, color, 4, cv2.LINE_AA)
        else:
            for c in (left_curve, right_curve):
                if c is not None:
                    cv2.polylines(output, [c.reshape(-1, 1, 2)], False, (57, 206, 166), 4, cv2.LINE_AA)

        # 2. COCO Vehicle Detection
        vehicles = self._detect_vehicles_coco(frame)
        for v in vehicles:
            vx1, vy1, vx2, vy2 = v.box
            v_color = (82, 82, 224) if v.proximity == "CLOSE" else (57, 206, 166)
            cv2.rectangle(output, (vx1, vy1), (vx2, vy2), v_color, 2)
            tag = f"{v.label} {int(v.confidence * 100)}%"
            cv2.putText(
                output,
                tag,
                (vx1, max(22, vy1 - 8)),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.6,
                v_color,
                2,
                cv2.LINE_AA,
            )

        self._draw_hud(output, status, offset_ratio, len(vehicles))
        return output, LaneResult(status=status, offset_ratio=offset_ratio, vehicles=vehicles)

    def _extract_lane_curve(
        self,
        prob_map: np.ndarray,
        orig_w: int,
        orig_h: int,
        prob_thresh: float = 0.08,
    ) -> Optional[np.ndarray]:
        xs: list[float] = []
        ys: list[float] = []
        # Scan road portion (row 85..285 of 288)
        for r in range(85, self._IN_H - 3, 3):
            row = prob_map[r]
            max_p = float(np.max(row))
            if max_p < prob_thresh:
                continue
            peak_c = int(np.argmax(row))
            c0 = max(0, peak_c - 8)
            c1 = min(self._IN_W, peak_c + 9)
            weights = row[c0:c1]
            col_x = float(np.sum(np.arange(c0, c1) * weights) / max(np.sum(weights), 1e-6))
            xs.append(col_x * (orig_w / self._IN_W))
            ys.append(r * (orig_h / self._IN_H))

        if len(xs) < 4:
            return None

        deg = 2 if len(xs) >= 7 else 1
        poly = np.polyfit(ys, xs, deg)
        y_min, y_max = min(ys), max(ys)
        plot_y = np.linspace(y_min, y_max, num=16, dtype=np.int32)
        if deg == 2:
            plot_x = poly[0] * (plot_y ** 2) + poly[1] * plot_y + poly[2]
        else:
            plot_x = poly[0] * plot_y + poly[1]
        plot_x = np.clip(plot_x, 0, orig_w - 1)
        return np.column_stack([plot_x, plot_y]).astype(np.int32)

    def _detect_vehicles_coco(self, frame: np.ndarray) -> list[DetectedVehicle]:
        if self._coco_sess is None or self._coco_in is None:
            return []
        h, w = frame.shape[:2]
        rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
        inp = np.expand_dims(rgb, axis=0)
        boxes, classes, scores, num = self._coco_sess.run(None, {self._coco_in: inp})
        n = int(num[0])
        vehicles: list[DetectedVehicle] = []
        for i in range(n):
            score = float(scores[0][i])
            cls_id = int(classes[0][i])
            if score < 0.35 or cls_id not in COCO_VEHICLE_CLASSES:
                continue
            ymin, xmin, ymax, xmax = boxes[0][i]
            bx1, by1, bx2, by2 = (
                int(xmin * w),
                int(ymin * h),
                int(xmax * w),
                int(ymax * h),
            )
            prox = "CLOSE" if (xmax - xmin) >= 0.25 or ymax >= 0.68 else "SAFE"
            duplicate = False
            for existing in vehicles:
                ex1, ey1, ex2, ey2 = existing.box
                ix1, iy1 = max(bx1, ex1), max(by1, ey1)
                ix2, iy2 = min(bx2, ex2), min(by2, ey2)
                inter = max(0, ix2 - ix1) * max(0, iy2 - iy1)
                area = max(1, (bx2 - bx1) * (by2 - by1))
                if inter / area > 0.5:
                    duplicate = True
                    break
            if duplicate:
                continue
            vehicles.append(
                DetectedVehicle(
                    label=COCO_VEHICLE_CLASSES[cls_id],
                    confidence=score,
                    box=(bx1, by1, bx2, by2),
                    proximity=prox,
                )
            )
        return vehicles

    @staticmethod
    def _draw_hud(frame: np.ndarray, status: str, offset_ratio: float, n_vehicles: int) -> None:
        if status == "NORMAL":
            bg, fg = (57, 206, 166), (0, 31, 21)
            label = f"LANE CENTERED ({offset_ratio:+.2f}) | Vehicles: {n_vehicles}"
        elif status.startswith("WARNING"):
            bg, fg = (68, 181, 242), (0, 25, 39)
            direction = "RIGHT" if status == "WARNING_RIGHT" else "LEFT"
            label = f"LANE DEPARTURE: {direction} ({offset_ratio:+.2f}) | Vehicles: {n_vehicles}"
        else:
            bg, fg = (112, 100, 91), (255, 255, 255)
            label = f"SEARCHING LANE... | Vehicles: {n_vehicles}"

        cv2.rectangle(frame, (16, 16), (560, 56), bg, -1)
        cv2.putText(frame, label, (28, 42), cv2.FONT_HERSHEY_SIMPLEX, 0.58, fg, 2, cv2.LINE_AA)


def parse_source(src: str):
    return int(src) if src.isdigit() else src


def main() -> None:
    parser = argparse.ArgumentParser(description="MargaRaksa U-Net Lane & Vehicle Prototype")
    parser.add_argument("--source", default="../assets/jalan.webm", help="Camera index (0), video path, or image path")
    parser.add_argument("--save", default="", help="Optional path to save annotated output image")
    parser.add_argument("--headless", action="store_true", help="Process without opening GUI window")
    args = parser.parse_args()

    detector = LaneDepartureDetector()
    src = parse_source(args.source)

    if isinstance(src, str) and src.lower().endswith((".jpg", ".jpeg", ".png")):
        frame = cv2.imread(src)
        if frame is None:
            raise FileNotFoundError(f"Could not read image: {src}")
        annotated, result = detector.process_frame(frame)
        print(
            f"Result -> status={result.status}, offset={result.offset_ratio:+.3f}, "
            f"vehicles={[(v.label, round(v.confidence, 2)) for v in result.vehicles]}"
        )
        if args.save:
            cv2.imwrite(args.save, annotated)
        if not args.headless:
            cv2.imshow("MargaRaksa - U-Net Lane & Vehicle Detection", annotated)
            cv2.waitKey(0)
            cv2.destroyAllWindows()
        return

    cap = cv2.VideoCapture(src)
    if not cap.isOpened():
        raise RuntimeError(f"Cannot open camera/video source: {args.source}")

    try:
        while True:
            ret, frame = cap.read()
            if not ret:
                break
            annotated, _ = detector.process_frame(frame)
            if not args.headless:
                cv2.imshow("MargaRaksa - U-Net Lane & Vehicle Detection", annotated)
                if cv2.waitKey(1) & 0xFF == ord("q"):
                    break
    finally:
        cap.release()
        cv2.destroyAllWindows()


if __name__ == "__main__":
    main()
