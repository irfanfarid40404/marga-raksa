"""Combined Road Lane + Driver Drowsiness Test Runner for MargaRaksa.

Usage:
    python3 main_monitor.py --lane ../assets/images/road_lane_feed.jpg --driver 0
    python3 main_monitor.py --lane video_jalan.mp4 --driver 0
"""

from __future__ import annotations

import argparse
from typing import Union

import cv2
import numpy as np

from driver_drowsiness import DriverDrowsinessDetector
from lane_detection import LaneDepartureDetector


def open_source(src: str) -> tuple[bool, Union[np.ndarray, cv2.VideoCapture]]:
    if src.lower().endswith((".jpg", ".jpeg", ".png")):
        img = cv2.imread(src)
        if img is None:
            raise FileNotFoundError(f"Could not read image: {src}")
        return True, img
    cap = cv2.VideoCapture(int(src) if src.isdigit() else src)
    if not cap.isOpened():
        raise RuntimeError(f"Cannot open source: {src}")
    return False, cap


def read_frame(is_image: bool, handle: Union[np.ndarray, cv2.VideoCapture]) -> np.ndarray | None:
    if is_image:
        return handle.copy()  # type: ignore[union-attr]
    ret, frame = handle.read()  # type: ignore[union-attr]
    if not ret:
        # Loop video files automatically
        handle.set(cv2.CAP_PROP_POS_FRAMES, 0)  # type: ignore[union-attr]
        ret, frame = handle.read()  # type: ignore[union-attr]
    return frame if ret else None


def main() -> None:
    parser = argparse.ArgumentParser(description="MargaRaksa Dual-Camera Prototype")
    parser.add_argument("--lane", default="../assets/images/road_lane_feed.jpg", help="Road lane camera/video/image")
    parser.add_argument("--driver", default="0", help="Driver front camera/video/image")
    args = parser.parse_args()

    lane_is_img, lane_handle = open_source(args.lane)
    drv_is_img, drv_handle = open_source(args.driver)

    lane_detector = LaneDepartureDetector()
    driver_detector = DriverDrowsinessDetector()

    mode = "split"  # "split" | "lane" | "driver"
    print("Controls: [s] Split view | [1] Road Lane | [2] Driver Cabin | [q] Quit")

    try:
        while True:
            lane_frame = read_frame(lane_is_img, lane_handle)
            drv_frame = read_frame(drv_is_img, drv_handle)
            if lane_frame is None or drv_frame is None:
                break

            lane_out, _ = lane_detector.process_frame(lane_frame)
            drv_out, _ = driver_detector.process_frame(drv_frame)

            if mode == "lane":
                view = lane_out
            elif mode == "driver":
                view = drv_out
            else:
                target_h = 480
                l_resized = cv2.resize(lane_out, (int(lane_out.shape[1] * target_h / lane_out.shape[0]), target_h))
                d_resized = cv2.resize(drv_out, (int(drv_out.shape[1] * target_h / drv_out.shape[0]), target_h))
                view = np.hstack([l_resized, d_resized])

            cv2.imshow("MargaRaksa - Dual Camera Prototype", view)
            key = cv2.waitKey(30) & 0xFF
            if key == ord("q"):
                break
            elif key == ord("1"):
                mode = "lane"
            elif key == ord("2"):
                mode = "driver"
            elif key == ord("s"):
                mode = "split"
    finally:
        if not lane_is_img:
            lane_handle.release()  # type: ignore[union-attr]
        if not drv_is_img:
            drv_handle.release()  # type: ignore[union-attr]
        cv2.destroyAllWindows()


if __name__ == "__main__":
    main()
