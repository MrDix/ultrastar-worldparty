person.wpn is the network that cuts out the person in the middle of a webcam
photo. The game calculates everything on this computer. Without this file the
game works, too, the photos are then used with their background.

Origin: "Interactive Image Segmenter (MagicTouch)" of the MediaPipe project,
Copyright The MediaPipe Authors, licensed under the Apache License 2.0, see
License.txt.
https://storage.googleapis.com/mediapipe-models/interactive_segmenter/magic_touch/float32/1/magic_touch.tflite

Changes: the file was converted to a simple format of its own for this game with
dists/convert_cutout_network.py of the source code. The weights were not changed,
only the order in the file.
