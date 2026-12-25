"""Driver Drowsiness Detection Prototype for MargaRaksa (LaneGuard).

Detects driver face and eye state (open vs closed) to flag fatigue/drowsiness:
- Uses MediaPipe FaceMesh (EAR) if `mediapipe` is installed.
- Uses OpenCV `FaceDetectorYN` (YuNet ONNX) + eye-region contrast/edge analysis
  out-of-the-box with `opencv-python` + `numpy`.

Usage:
    python3 driver_drowsiness.py --source 0
    python3 driver_drowsiness.py --source ../assets/images/driver_cabin_feed.jpg
"""

from __future__ import annotations

import argparse
import time
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Optional, Tuple

import cv2
import numpy as np

try:
    import mediapipe as mp  # type: ignore

    HAS_MEDIAPIPE = True
except ImportError:
    mp = None
    HAS_MEDIAPIPE = False


MODELS_DIR = Path(__file__).resolve().parent / "models"
YUNET_PATH = MODELS_DIR / "face_detection_yunet_2023mar.onnx"
YUNET_URL = (
    "https://github.com/opencv/opencv_zoo/raw/main/models/"
    "face_detection_yunet/face_detection_yunet_2023mar.onnx"
)


def ensure_yunet() -> Path:
    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    if not YUNET_PATH.exists():
        print(f"Downloading {YUNET_PATH.name}...")
        urllib.request.urlretrieve(YUNET_URL, YUNET_PATH)
    return YUNET_PATH


@dataclass
class DriverResult:
    status: str  # "NORMAL" | "WARNING" | "CRITICAL" | "NO_FACE"
    eyes_open: Optional[bool]
    closed_seconds: float
    score: Optional[float] = None


class DriverDrowsinessDetector:
    _LEFT_EYE = [362, 385, 387, 263, 373, 380]
    _RIGHT_EYE = [33, 160, 158, 133, 153, 144]

    def __init__(
        self,
        ear_threshold: float = 0.22,
        eye_open_threshold: float = 18.0,
        drowsy_seconds: float = 1.5,
        use_mediapipe: bool = HAS_MEDIAPIPE,
    ) -> None:
        self.ear_threshold = ear_threshold
        self.eye_open_threshold = eye_open_threshold
        self.drowsy_seconds = drowsy_seconds
        self.use_mediapipe = use_mediapipe and HAS_MEDIAPIPE

        self._closed_since: Optional[float] = None
        self._face_mesh = None
        self._yunet = None
        self._yunet_size: Optional[Tuple[int, int]] = None

        if self.use_mediapipe:
            self._face_mesh = mp.solutions.face_mesh.FaceMesh(
                max_num_faces=1,
                refine_landmarks=True,
                min_detection_confidence=0.5,
                min_tracking_confidence=0.5,
            )
        else:
            model_path = ensure_yunet()
            self._yunet = cv2.FaceDetectorYN.create(
                str(model_path), "", (320, 320), score_threshold=0.6
            )

    def process_frame(self, frame: np.ndarray) -> Tuple[np.ndarray, DriverResult]:
        output = frame.copy()
        now = time.monotonic()

        if self.use_mediapipe:
            result = self._process_mediapipe(output, now)
        else:
            result = self._process_yunet(output, now)

        self._draw_hud(output, result)
        return output, result

    def _process_mediapipe(self, frame: np.ndarray, now: float) -> DriverResult:
        h, w = frame.shape[:2]
        rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
        res = self._face_mesh.process(rgb)

        if not res.multi_face_landmarks:
            self._closed_since = None
            return DriverResult(status="NO_FACE", eyes_open=None, closed_seconds=0.0)

        lm = res.multi_face_landmarks[0].landmark
        pts = np.array([(p.x * w, p.y * h) for p in lm], dtype=np.float32)

        left_ear = self._calc_ear(pts[self._LEFT_EYE])
        right_ear = self._calc_ear(pts[self._RIGHT_EYE])
        ear = (left_ear + right_ear) / 2.0

        eyes_open = ear >= self.ear_threshold
        closed_sec = self._update_timer(eyes_open, now)

        for idx in self._LEFT_EYE + self._RIGHT_EYE:
            x, y = int(pts[idx][0]), int(pts[idx][1])
            cv2.circle(
                frame,
                (x, y),
                2,
                (57, 206, 166) if eyes_open else (82, 82, 224),
                -1,
            )

        status = self._classify_status(eyes_open, closed_sec)
        return DriverResult(
            status=status, eyes_open=eyes_open, closed_seconds=closed_sec, score=ear
        )

    def _process_yunet(self, frame: np.ndarray, now: float) -> DriverResult:
        h, w = frame.shape[:2]
        if self._yunet_size != (w, h):
            self._yunet.setInputSize((w, h))
            self._yunet_size = (w, h)

        _, faces = self._yunet.detect(frame)
        if faces is None or len(faces) == 0:
            self._closed_since = None
            return DriverResult(status="NO_FACE", eyes_open=None, closed_seconds=0.0)

        # Pick largest / highest-score face
        face = max(faces, key=lambda f: f[2] * f[3])
        fx, fy, fw, fh = int(face[0]), int(face[1]), int(face[2]), int(face[3])
        re_x, re_y = int(face[4]), int(face[5])
        le_x, le_y = int(face[6]), int(face[7])

        self._draw_reticle(frame, fx, fy, fw, fh)

        gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
        eye_radius_x = max(10, int(fw * 0.11))
        eye_radius_y = max(6, int(fh * 0.06))

        right_score = self._eye_openness_score(gray, re_x, re_y, eye_radius_x, eye_radius_y)
        left_score = self._eye_openness_score(gray, le_x, le_y, eye_radius_x, eye_radius_y)
        avg_score = (right_score + left_score) / 2.0

        eyes_open = avg_score >= self.eye_open_threshold
        eye_color = (57, 206, 166) if eyes_open else (82, 82, 224)
        cv2.circle(frame, (re_x, re_y), 4, eye_color, -1)
        cv2.circle(frame, (le_x, le_y), 4, eye_color, -1)

        closed_sec = self._update_timer(eyes_open, now)
        status = self._classify_status(eyes_open, closed_sec)
        return DriverResult(
            status=status,
            eyes_open=eyes_open,
            closed_seconds=closed_sec,
            score=avg_score,
        )

    @staticmethod
    def _eye_openness_score(
        gray: np.ndarray, cx: int, cy: int, rx: int, ry: int
    ) -> float:
        h, w = gray.shape[:2]
        x1, x2 = max(0, cx - rx), min(w, cx + rx)
        y1, y2 = max(0, cy - ry), min(h, cy + ry)
        patch = gray[y1:y2, x1:x2]
        if patch.size == 0:
            return 0.0
        # Open eyes have stronger vertical intensity contrast & Sobel-Y edges
        sobel_y = cv2.Sobel(patch, cv2.CV_64F, 0, 1, ksize=3)
        edge_energy = float(np.mean(np.abs(sobel_y)))
        contrast = float(np.std(patch))
        return 0.6 * edge_energy + 0.4 * contrast

    def _update_timer(self, eyes_open: bool, now: float) -> float:
        if eyes_open:
            self._closed_since = None
            return 0.0
        if self._closed_since is None:
            self._closed_since = now
        return now - self._closed_since

    def _classify_status(self, eyes_open: bool, closed_sec: float) -> str:
        if eyes_open:
            return "NORMAL"
        if closed_sec >= self.drowsy_seconds:
            return "CRITICAL"
        return "WARNING"

    @staticmethod
    def _calc_ear(eye_pts: np.ndarray) -> float:
        v1 = np.linalg.norm(eye_pts[1] - eye_pts[5])
        v2 = np.linalg.norm(eye_pts[2] - eye_pts[4])
        h = np.linalg.norm(eye_pts[0] - eye_pts[3])
        return float((v1 + v2) / (2.0 * max(h, 1e-6)))

    @staticmethod
    def _draw_reticle(frame: np.ndarray, x: int, y: int, w: int, h: int) -> None:
        c = (57, 206, 166)
        d = max(14, w // 6)
        t = 2
        cv2.line(frame, (x, y), (x + d, y), c, t)
        cv2.line(frame, (x, y), (x, y + d), c, t)
        cv2.line(frame, (x + w, y), (x + w - d, y), c, t)
        cv2.line(frame, (x + w, y), (x + w, y + d), c, t)
        cv2.line(frame, (x, y + h), (x + d, y + h), c, t)
        cv2.line(frame, (x, y + h), (x, y + h - d), c, t)
        cv2.line(frame, (x + w, y + h), (x + w - d, y + h), c, t)
        cv2.line(frame, (x + w, y + h), (x + w, y + h - d), c, t)

    @staticmethod
    def _draw_hud(frame: np.ndarray, result: DriverResult) -> None:
        if result.status == "NORMAL":
            bg = (57, 206, 166)
            fg = (0, 31, 21)
            label = "DRIVER ALERT (Eyes: Open)"
        elif result.status == "WARNING":
            bg = (68, 181, 242)
            fg = (0, 25, 39)
            label = f"EYES CLOSED ({result.closed_seconds:.1f}s)"
        elif result.status == "CRITICAL":
            bg = (82, 82, 224)
            fg = (255, 255, 255)
            label = f"FATIGUE DETECTED ({result.closed_seconds:.1f}s)!"
        else:
            bg = (112, 100, 91)
            fg = (255, 255, 255)
            label = "NO FACE DETECTED"

        if result.score is not None:
            label += f" | {result.score:.1f}"

        cv2.rectangle(frame, (16, 16), (480, 56), bg, -1)
        cv2.putText(
            frame, label, (28, 42), cv2.FONT_HERSHEY_SIMPLEX, 0.58, fg, 2, cv2.LINE_AA
        )


def parse_source(src: str):
    return int(src) if src.isdigit() else src


def main() -> None:
    parser = argparse.ArgumentParser(description="MargaRaksa Driver Drowsiness Prototype")
    parser.add_argument(
        "--source", default="0", help="Camera index (0), video path, or image path"
    )
    parser.add_argument("--save", default="", help="Optional path to save output image")
    parser.add_argument(
        "--headless", action="store_true", help="Process without opening GUI window"
    )
    args = parser.parse_args()

    detector = DriverDrowsinessDetector()
    src = parse_source(args.source)

    if isinstance(src, str) and src.lower().endswith((".jpg", ".jpeg", ".png")):
        frame = cv2.imread(src)
        if frame is None:
            raise FileNotFoundError(f"Could not read image: {src}")
        annotated, result = detector.process_frame(frame)
        print(
            f"Driver Result -> status={result.status}, eyes_open={result.eyes_open}, score={result.score}"
        )
        if args.save:
            cv2.imwrite(args.save, annotated)
            print(f"Saved annotated image to {args.save}")
        if not args.headless:
            cv2.imshow("MargaRaksa - Driver Drowsiness Detection", annotated)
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
                cv2.imshow("MargaRaksa - Driver Drowsiness Detection", annotated)
                if cv2.waitKey(1) & 0xFF == ord("q"):
                    break
    finally:
        cap.release()
        cv2.destroyAllWindows()


if __name__ == "__main__":
    main()
