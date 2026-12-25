# MargaRaksa — Python Camera Detection Prototype

Prototype Python untuk menguji dua modul deteksi sebelum integrasi ke aplikasi Flutter:

1. **`lane_detection.py`** — Deteksi garis marka jalan (HLS filter + Canny + HoughLinesP) dan peringatan *Lane Departure* (kiri/kanan).
2. **`driver_drowsiness.py`** — Deteksi wajah & mata pengemudi (*Driver Fatigue*):
   - Otomatis memakai **MediaPipe FaceMesh (EAR)** jika `mediapipe` terpasang.
   - Otomatis fallback ke **OpenCV Haar Cascade** (mengunduh XML ke `models/` saat pertama kali dijalankan) jika hanya ada `opencv-python` + `numpy`.
3. **`main_monitor.py`** — Menjalankan kedua deteksi bersamaan (*split view*, tekan `1` untuk Road Lane, `2` untuk Driver Cabin, `s` untuk Split, `q` untuk keluar).

## Cara Menjalankan

Masuk ke folder `python_prototype`:
```sh
cd python_prototype
```

### 1. Tes Deteksi Marka Jalan
Dengan gambar contoh dari project:
```sh
python3 lane_detection.py --source ../assets/images/road_lane_feed.jpg
```
Dengan video atau kamera:
```sh
python3 lane_detection.py --source 0
```

### 2. Tes Deteksi Wajah Ngantuk (Kamera Depan MacBook)
```sh
python3 driver_drowsiness.py --source 0
```
Atau dengan gambar contoh:
```sh
python3 driver_drowsiness.py --source ../assets/images/driver_cabin_feed.jpg
```

### 3. Tes Gabungan (Gambar Jalan + Webcam Depan)
```sh
python3 main_monitor.py --lane ../assets/images/road_lane_feed.jpg --driver 0
```
