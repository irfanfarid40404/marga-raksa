"""Advanced Lane Lines Detection (tatsuyah / Udacity pipeline) for MargaRaksa.

Implements the full pipeline from `tatsuyah/Lane-Lines-Detection-Python-OpenCV`:
1. Gradient Thresholds (Sobel X, Sobel Y, Magnitude, Direction)
2. Color Threshold (HLS S-channel + high-lightness white line boost)
3. Perspective Transform (Bird's-Eye View `warpPerspective` & `Minv`)
4. Histogram + Sliding Window (`np.polyfit(..., 2)`) & Skip Sliding Window
5. Curvature & Center Deviation + Sanity Check + Unwarp Overlay
6. Optional COCO Vehicle Detection (`ssd_mobilenet_v1_coco.onnx`)

Usage:
    python3 advanced_lane_detection.py --source ../assets/jalan.webm
    python3 advanced_lane_detection.py --source 0
"""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Optional, Tuple

import cv2
import numpy as np

try:
    import onnxruntime as ort

    HAS_ORT = True
except ImportError:
    ort = None
    HAS_ORT = False


COCO_VEHICLE_CLASSES = {
    2: "Bicycle",
    3: "Car",
    4: "Motorcycle",
    6: "Bus",
    8: "Truck",
}
COCO_ONNX_PATH = (
    Path(__file__).resolve().parent / "models" / "ssd_mobilenet_v1_coco.onnx"
)


def abs_sobel_thresh(
    gray: np.ndarray, orient: str = "x", sobel_kernel: int = 3, thresh: Tuple[int, int] = (20, 100)
) -> np.ndarray:
    is_x = 1 if orient == "x" else 0
    sobel = cv2.Sobel(gray, cv2.CV_64F, is_x, 1 - is_x, ksize=sobel_kernel)
    abs_sobel = np.absolute(sobel)
    max_val = np.max(abs_sobel)
    if max_val == 0:
        return np.zeros_like(gray, dtype=np.uint8)
    scaled = np.uint8(255 * abs_sobel / max_val)
    binary = np.zeros_like(scaled, dtype=np.uint8)
    binary[(scaled >= thresh[0]) & (scaled <= thresh[1])] = 1
    return binary


def mag_thresh(
    gray: np.ndarray, sobel_kernel: int = 3, thresh: Tuple[int, int] = (30, 100)
) -> np.ndarray:
    sobelx = cv2.Sobel(gray, cv2.CV_64F, 1, 0, ksize=sobel_kernel)
    sobely = cv2.Sobel(gray, cv2.CV_64F, 0, 1, ksize=sobel_kernel)
    abs_sobel = np.sqrt(sobelx**2 + sobely**2)
    max_val = np.max(abs_sobel)
    if max_val == 0:
        return np.zeros_like(gray, dtype=np.uint8)
    scaled = np.uint8(255 * abs_sobel / max_val)
    binary = np.zeros_like(scaled, dtype=np.uint8)
    binary[(scaled >= thresh[0]) & (scaled <= thresh[1])] = 1
    return binary


def dir_threshold(
    gray: np.ndarray, sobel_kernel: int = 3, thresh: Tuple[float, float] = (0.7, 1.3)
) -> np.ndarray:
    sobelx = cv2.Sobel(gray, cv2.CV_64F, 1, 0, ksize=sobel_kernel)
    sobely = cv2.Sobel(gray, cv2.CV_64F, 0, 1, ksize=sobel_kernel)
    grad_dir = np.arctan2(np.absolute(sobely), np.absolute(sobelx))
    binary = np.zeros_like(grad_dir, dtype=np.uint8)
    binary[(grad_dir >= thresh[0]) & (grad_dir <= thresh[1])] = 1
    return binary


def apply_thresholds(bgr_image: np.ndarray, ksize: int = 3) -> np.ndarray:
    gray = cv2.cvtColor(bgr_image, cv2.COLOR_BGR2GRAY)
    gradx = abs_sobel_thresh(gray, orient="x", sobel_kernel=ksize, thresh=(20, 100))
    grady = abs_sobel_thresh(gray, orient="y", sobel_kernel=ksize, thresh=(20, 100))
    mag_bin = mag_thresh(gray, sobel_kernel=ksize, thresh=(30, 100))
    dir_bin = dir_threshold(gray, sobel_kernel=ksize, thresh=(0.7, 1.3))
    combined = np.zeros_like(dir_bin, dtype=np.uint8)
    combined[((gradx == 1) & (grady == 1)) | ((mag_bin == 1) & (dir_bin == 1))] = 1
    return combined


def apply_color_threshold(bgr_image: np.ndarray) -> np.ndarray:
    hls = cv2.cvtColor(bgr_image, cv2.COLOR_BGR2HLS)
    l_channel = hls[:, :, 1]
    s_channel = hls[:, :, 2]
    binary = np.zeros_like(s_channel, dtype=np.uint8)
    # Yellow/saturated markings (S-channel) + bright white markings (L-channel)
    binary[((s_channel >= 170) & (s_channel <= 255)) | (l_channel >= 195)] = 1
    return binary


def warp(binary: np.ndarray) -> Tuple[np.ndarray, np.ndarray]:
    h, w = binary.shape[:2]
    # Proportional trapezoid matching tatsuyah's 1280x720 src/dst ratios (excluding hood)
    src = np.float32([
        [w * 0.54, h * 0.60],  # top-right
        [w * 0.85, h * 0.88],  # bottom-right
        [w * 0.17, h * 0.88],  # bottom-left
        [w * 0.45, h * 0.60],  # top-left
    ])
    dst = np.float32([
        [w * 0.72, 0],
        [w * 0.72, h],
        [w * 0.22, h],
        [w * 0.22, 0],
    ])
    m = cv2.getPerspectiveTransform(src, dst)
    m_inv = cv2.getPerspectiveTransform(dst, src)
    warped = cv2.warpPerspective(binary, m, (w, h), flags=cv2.INTER_LINEAR)
    return warped, m_inv


class AdvancedLaneDetector:
    def __init__(self) -> None:
        self.left_fit: Optional[np.ndarray] = None
        self.right_fit: Optional[np.ndarray] = None
        self.used_ret: Optional[dict] = None
        self._coco_sess = None
        self._coco_in: Optional[str] = None
        if HAS_ORT and COCO_ONNX_PATH.exists():
            self._coco_sess = ort.InferenceSession(str(COCO_ONNX_PATH))
            self._coco_in = self._coco_sess.get_inputs()[0].name

    def process_image(self, image: np.ndarray) -> np.ndarray:
        h, w = image.shape[:2]
        grad_bin = apply_thresholds(image)
        color_bin = apply_color_threshold(image)
        combined = np.zeros_like(grad_bin)
        combined[(color_bin == 1) | (grad_bin == 1)] = 1

        binary_warped, m_inv = warp(combined)

        if self.left_fit is None or self.right_fit is None:
            ret = self._slide_window(binary_warped)
        else:
            ret = self._skip_sliding_window(binary_warped, self.left_fit, self.right_fit)
            if ret is None:
                ret = self._slide_window(binary_warped)

        if ret is not None:
            left_curverad, right_curverad = self._measure_curvature(ret, h, w)
            slope_left = ret["left_fitx"][0] - ret["left_fitx"][-1]
            slope_right = ret["right_fitx"][0] - ret["right_fitx"][-1]
            slope_diff = abs(slope_left - slope_right)
            curve_diff = abs(left_curverad - right_curverad)

            if self.used_ret is not None and (slope_diff > 220 or curve_diff > 15000):
                ret = self.used_ret
            else:
                self.left_fit = ret["left_fit"]
                self.right_fit = ret["right_fit"]
                self.used_ret = ret
        elif self.used_ret is not None:
            ret = self.used_ret

        if ret is None:
            return image.copy()

        result = self._draw_lane_lines(image, binary_warped, m_inv, ret)

        left_curverad, _ = self._measure_curvature(ret, h, w)
        xm_per_pix = 3.7 / (w * 0.55)
        lane_center = (ret["left_fitx"][-1] + ret["right_fitx"][-1]) / 2.0
        deviation = (w / 2.0 - lane_center) * xm_per_pix
        direction = "kiri" if deviation < 0 else "kanan"

        cv2.putText(
            result,
            f"Radius Kelengkungan = {round(left_curverad, 1)} m",
            (30, 50),
            cv2.FONT_HERSHEY_SIMPLEX,
            0.9,
            (255, 255, 255),
            2,
            cv2.LINE_AA,
        )
        cv2.putText(
            result,
            f"Posisi {round(abs(deviation), 2)} m di {direction} tengah",
            (30, 90),
            cv2.FONT_HERSHEY_SIMPLEX,
            0.9,
            (255, 255, 255),
            2,
            cv2.LINE_AA,
        )

        # COCO Vehicle Detection overlay
        self._draw_vehicles(result)
        return result

    def _slide_window(self, binary_warped: np.ndarray) -> Optional[dict]:
        h, w = binary_warped.shape[:2]
        histogram = np.sum(binary_warped[h // 2 :, :], axis=0)
        midpoint = w // 2
        leftx_base = int(np.argmax(histogram[:midpoint]))
        rightx_base = int(np.argmax(histogram[midpoint:])) + midpoint

        nwindows = 9
        window_height = h // nwindows
        nonzeroy, nonzerox = binary_warped.nonzero()

        leftx_current = leftx_base
        rightx_current = rightx_base
        margin = max(60, w // 12)
        minpix = 40

        left_lane_inds = []
        right_lane_inds = []

        for window in range(nwindows):
            win_y_low = h - (window + 1) * window_height
            win_y_high = h - window * window_height
            good_left = (
                (nonzeroy >= win_y_low)
                & (nonzeroy < win_y_high)
                & (nonzerox >= leftx_current - margin)
                & (nonzerox < leftx_current + margin)
            ).nonzero()[0]
            good_right = (
                (nonzeroy >= win_y_low)
                & (nonzeroy < win_y_high)
                & (nonzerox >= rightx_current - margin)
                & (nonzerox < rightx_current + margin)
            ).nonzero()[0]
            left_lane_inds.append(good_left)
            right_lane_inds.append(good_right)
            if len(good_left) > minpix:
                leftx_current = int(np.mean(nonzerox[good_left]))
            if len(good_right) > minpix:
                rightx_current = int(np.mean(nonzerox[good_right]))

        left_idx = np.concatenate(left_lane_inds)
        right_idx = np.concatenate(right_lane_inds)
        if len(left_idx) < 20 or len(right_idx) < 20:
            return None

        left_fit = np.polyfit(nonzeroy[left_idx], nonzerox[left_idx], 2)
        right_fit = np.polyfit(nonzeroy[right_idx], nonzerox[right_idx], 2)
        ploty = np.linspace(0, h - 1, h)
        left_fitx = left_fit[0] * ploty**2 + left_fit[1] * ploty + left_fit[2]
        right_fitx = right_fit[0] * ploty**2 + right_fit[1] * ploty + right_fit[2]
        return {
            "left_fit": left_fit,
            "right_fit": right_fit,
            "left_fitx": left_fitx,
            "right_fitx": right_fitx,
            "ploty": ploty,
        }

    def _skip_sliding_window(
        self, binary_warped: np.ndarray, left_fit: np.ndarray, right_fit: np.ndarray
    ) -> Optional[dict]:
        h, w = binary_warped.shape[:2]
        nonzeroy, nonzerox = binary_warped.nonzero()
        margin = max(60, w // 12)
        left_idx = (
            nonzerox
            > (left_fit[0] * nonzeroy**2 + left_fit[1] * nonzeroy + left_fit[2] - margin)
        ) & (
            nonzerox
            < (left_fit[0] * nonzeroy**2 + left_fit[1] * nonzeroy + left_fit[2] + margin)
        )
        right_idx = (
            nonzerox
            > (right_fit[0] * nonzeroy**2 + right_fit[1] * nonzeroy + right_fit[2] - margin)
        ) & (
            nonzerox
            < (right_fit[0] * nonzeroy**2 + right_fit[1] * nonzeroy + right_fit[2] + margin)
        )
        if np.sum(left_idx) < 20 or np.sum(right_idx) < 20:
            return None

        new_left = np.polyfit(nonzeroy[left_idx], nonzerox[left_idx], 2)
        new_right = np.polyfit(nonzeroy[right_idx], nonzerox[right_idx], 2)
        ploty = np.linspace(0, h - 1, h)
        return {
            "left_fit": new_left,
            "right_fit": new_right,
            "left_fitx": new_left[0] * ploty**2 + new_left[1] * ploty + new_left[2],
            "right_fitx": new_right[0] * ploty**2 + new_right[1] * ploty + new_right[2],
            "ploty": ploty,
        }

    @staticmethod
    def _measure_curvature(ret: dict, h: int, w: int) -> Tuple[float, float]:
        ym_per_pix = 30.0 / h
        xm_per_pix = 3.7 / (w * 0.55)
        ploty = ret["ploty"]
        leftx = ret["left_fitx"][::-1]
        rightx = ret["right_fitx"][::-1]
        y_eval = np.max(ploty)
        left_cr = np.polyfit(ploty * ym_per_pix, leftx * xm_per_pix, 2)
        right_cr = np.polyfit(ploty * ym_per_pix, rightx * xm_per_pix, 2)
        l_rad = ((1 + (2 * left_cr[0] * y_eval * ym_per_pix + left_cr[1]) ** 2) ** 1.5) / max(
            abs(2 * left_cr[0]), 1e-6
        )
        r_rad = ((1 + (2 * right_cr[0] * y_eval * ym_per_pix + right_cr[1]) ** 2) ** 1.5) / max(
            abs(2 * right_cr[0]), 1e-6
        )
        return float(l_rad), float(r_rad)

    @staticmethod
    def _draw_lane_lines(
        original: np.ndarray, warped: np.ndarray, m_inv: np.ndarray, ret: dict
    ) -> np.ndarray:
        warp_zero = np.zeros_like(warped, dtype=np.uint8)
        color_warp = np.dstack((warp_zero, warp_zero, warp_zero))
        pts_left = np.array([np.transpose(np.vstack([ret["left_fitx"], ret["ploty"]]))])
        pts_right = np.array(
            [np.flipud(np.transpose(np.vstack([ret["right_fitx"], ret["ploty"]])))]
        )
        pts = np.hstack((pts_left, pts_right))
        cv2.fillPoly(color_warp, np.int32([pts]), (57, 206, 166))
        newwarp = cv2.warpPerspective(
            color_warp, m_inv, (original.shape[1], original.shape[0])
        )
        return cv2.addWeighted(original, 1.0, newwarp, 0.35, 0)

    def _draw_vehicles(self, frame: np.ndarray) -> None:
        if self._coco_sess is None or self._coco_in is None:
            return
        h, w = frame.shape[:2]
        rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
        boxes, classes, scores, num = self._coco_sess.run(
            None, {self._coco_in: np.expand_dims(rgb, axis=0)}
        )
        for i in range(int(num[0])):
            score = float(scores[0][i])
            cls_id = int(classes[0][i])
            if score < 0.35 or cls_id not in COCO_VEHICLE_CLASSES:
                continue
            ymin, xmin, ymax, xmax = boxes[0][i]
            bx1, by1, bx2, by2 = int(xmin * w), int(ymin * h), int(xmax * w), int(ymax * h)
            cv2.rectangle(frame, (bx1, by1), (bx2, by2), (57, 206, 166), 2)
            cv2.putText(
                frame,
                f"{COCO_VEHICLE_CLASSES[cls_id]} {int(score * 100)}%",
                (bx1, max(20, by1 - 8)),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.6,
                (57, 206, 166),
                2,
                cv2.LINE_AA,
            )


def main() -> None:
    parser = argparse.ArgumentParser(description="tatsuyah Advanced Lane Lines Prototype")
    parser.add_argument("--source", default="../assets/jalan.webm")
    parser.add_argument("--save", default="")
    parser.add_argument("--headless", action="store_true")
    args = parser.parse_args()

    detector = AdvancedLaneDetector()
    src = int(args.source) if args.source.isdigit() else args.source

    if isinstance(src, str) and src.lower().endswith((".jpg", ".jpeg", ".png")):
        img = cv2.imread(src)
        out = detector.process_image(img)
        if args.save:
            cv2.imwrite(args.save, out)
        if not args.headless:
            cv2.imshow("MargaRaksa - Advanced Lane Lines", out)
            cv2.waitKey(0)
            cv2.destroyAllWindows()
        return

    cap = cv2.VideoCapture(src)
    try:
        while True:
            ret, frame = cap.read()
            if not ret:
                break
            out = detector.process_image(frame)
            if not args.headless:
                cv2.imshow("MargaRaksa - Advanced Lane Lines", out)
                if cv2.waitKey(1) & 0xFF == ord("q"):
                    break
    finally:
        cap.release()
        cv2.destroyAllWindows()


if __name__ == "__main__":
    main()
