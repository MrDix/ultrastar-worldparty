#!/usr/bin/env python3
"""Converts the network that cuts out the photos of the players.

    dists/convert_cutout_network.py magic_touch.tflite game/resources/cutout/person.wpn

Needs numpy. The original file is available at the URL below, the result has
always the same content. "--reference" also prints the values of the original
network that tests/UnitTests.pas compares with, this needs the package
ai-edge-litert.

Format of the result, all numbers are little endian: "WPN1", then as 32 bit
integers the number of steps, the number of tensors, the input and the output
tensor. Then the steps, see src/base/UNetwork.pas: twelve 32 bit integers
(kind, tensors A and B, result, activation, stride, height and width of the
kernel, height, width and channels of the result, channels of A), followed by
weights and bias as 16 bit floats if it is a convolution."""
import hashlib
import struct
import sys

import numpy as np

URL = ("https://storage.googleapis.com/mediapipe-models/interactive_segmenter/"
       "magic_touch/float32/1/magic_touch.tflite")
SHA256 = "e24338a717c1b7ad8d159666677ef400babb7f33b8ad60c4d96db4ecf694cd25"

# operators of the original file and the kinds of UNetwork.pas
ADD, CONCATENATION, CONV_2D, DEPTHWISE_CONV_2D, DEQUANTIZE, LOGISTIC, MUL, RESIZE_BILINEAR, MEAN = \
    0, 2, 3, 4, 6, 14, 18, 23, 40
KINDS = {CONV_2D: 0, DEPTHWISE_CONV_2D: 1, ADD: 2, MUL: 3, LOGISTIC: 4, MEAN: 5, CONCATENATION: 6, RESIZE_BILINEAR: 7}
TYPES = {0: np.dtype("<f4"), 1: np.dtype("<f2"), 2: np.dtype("<i4")}
# position of the activation in the options of the operators
ACTIVATION = {CONV_2D: 3, DEPTHWISE_CONV_2D: 4, ADD: 0, MUL: 0, CONCATENATION: 1}


class Table:
    """a table of a FlatBuffers file"""

    def __init__(self, data, position):
        self.data, self.position = data, position
        self.fields = position - struct.unpack_from("<i", data, position)[0]

    def offset(self, field):
        size, = struct.unpack_from("<H", self.data, self.fields)
        return struct.unpack_from("<H", self.data, self.fields + 4 + 2 * field)[0] if 4 + 2 * field < size else 0

    def number(self, field, form, default=0):
        offset = self.offset(field)
        return struct.unpack_from(form, self.data, self.position + offset)[0] if offset else default

    def follow(self, position):
        return position + struct.unpack_from("<I", self.data, position)[0]

    def table(self, field):
        offset = self.offset(field)
        return Table(self.data, self.follow(self.position + offset)) if offset else None

    def vector(self, field):
        """number of elements and position of the first one"""
        offset = self.offset(field)
        if not offset:
            return 0, 0
        start = self.follow(self.position + offset)
        return struct.unpack_from("<I", self.data, start)[0], start + 4

    def tables(self, field):
        count, start = self.vector(field)
        return [Table(self.data, self.follow(start + 4 * i)) for i in range(count)]

    def integers(self, field):
        count, start = self.vector(field)
        return list(struct.unpack_from("<%di" % count, self.data, start))


def convert(data):
    model = Table(data, struct.unpack_from("<I", data)[0])
    codes = [max(code.number(0, "<b"), code.number(3, "<i")) for code in model.tables(1)]
    buffers = model.tables(4)
    graph, = model.tables(2)
    tensors = graph.tables(0)
    shapes = [tensor.integers(0) for tensor in tensors]
    constants = {}

    def constant(index):
        count, start = buffers[tensors[index].number(2, "<I")].vector(0)
        if not count:
            return None
        kind = TYPES[tensors[index].number(1, "<b")]
        return np.frombuffer(data, kind, count // kind.itemsize, start).reshape(shapes[index])

    steps = []
    for operator in graph.tables(3):
        code = codes[operator.number(0, "<I")]
        inputs, (result,) = operator.integers(1), operator.integers(2)
        if code == DEQUANTIZE:
            constants[result] = constant(inputs[0])
            continue
        options = operator.table(4)
        activation = options.number(ACTIVATION[code], "<b") if code in ACTIVATION else 0
        assert activation in (0, 1, 3)  # none, not negative, 0 to 6
        a, b = inputs[0], inputs[1] if code in (ADD, MUL, CONCATENATION) else -1
        height, width, channels = shapes[result][1:]
        stride = kernel_height = kernel_width = 0
        weights = b""
        if code in (CONV_2D, DEPTHWISE_CONV_2D):
            stride = options.number(1, "<i")
            assert stride == options.number(2, "<i")
            kernel, bias = constants[inputs[1]], constants[inputs[2]]
            kernel_height, kernel_width = kernel.shape[1:3]
            # without padding only if there is nothing to pad
            assert options.number(0, "<b") == 0 or kernel_height == kernel_width == 1
            assert kernel.dtype == bias.dtype == TYPES[1]
            weights = kernel.tobytes() + bias.tobytes()
        steps.append(struct.pack("<12i", KINDS[code], a, b, result, activation, stride, kernel_height, kernel_width,
                                 height, width, channels, shapes[a][3]) + weights)
    header = struct.pack("<4i", len(steps), len(tensors), graph.integers(1)[0], graph.integers(2)[0])
    return b"WPN1" + header + b"".join(steps)


def test_picture():
    """A drawn figure in front of a pattern, another one beside it. The same as
    DrawTestPicture in tests/UnitTests.pas"""
    y, x = np.mgrid[:512, :512]
    picture = np.zeros((512, 512, 3), np.int64)
    picture[:] = np.stack([70 + x // 8, 110 + y // 8, 150 - x // 16], -1)
    picture[(x // 32 + y // 32) % 2 == 0] += 12

    def ellipse(cx, cy, rx, ry, color):
        inside = ((x - cx) * ry) ** 2 + ((y - cy) * rx) ** 2 <= (rx * ry) ** 2
        picture[inside] = color

    for cx, cy, shirt in (470, 250, (40, 130, 60)), (256, 200, (170, 40, 50)):
        ellipse(cx, cy + 330, 170, 190, shirt)
        ellipse(cx, cy + 110, 34, 60, (205, 150, 120))   # neck
        ellipse(cx, cy - 20, 88, 108, (60, 40, 30))      # hair
        ellipse(cx, cy + 12, 70, 92, (224, 172, 140))    # face
        for side in -1, 1:
            ellipse(cx + side * 28, cy - 4, 12, 7, (245, 245, 245))
            ellipse(cx + side * 28, cy - 4, 6, 6, (50, 40, 40))
            ellipse(cx + side * 28, cy - 24, 16, 4, (60, 40, 30))
        ellipse(cx, cy + 28, 8, 14, (205, 150, 120))     # nose
        ellipse(cx, cy + 62, 26, 8, (170, 60, 60))       # mouth
    return picture


POINTS = 0.3, 0.42, 0.6, 0.8  # heights in the middle of the picture


def network_input():
    y, x = np.mgrid[:512, :512]
    points = np.zeros((512, 512))
    for height in POINTS:
        points = np.maximum(points, np.exp(-((x - 256) ** 2 + (y - height * 512) ** 2) / 128))
    return np.dstack([test_picture() / 255, points]).astype(np.float32)[None]


def reference(file_name):
    from ai_edge_litert.interpreter import Interpreter
    network = Interpreter(file_name)
    network.allocate_tensors()
    network.set_tensor(network.get_input_details()[0]["index"], network_input())
    network.invoke()
    return network.get_tensor(network.get_output_details()[0]["index"])[0, :, :, 0]


if __name__ == "__main__":
    with open(sys.argv[1], "rb") as file:
        original = file.read()
    if hashlib.sha256(original).hexdigest() != SHA256:
        sys.exit("not the expected file, see " + URL)
    converted = convert(original)
    with open(sys.argv[2], "wb") as file:
        file.write(converted)
    print(len(converted), "bytes, MD5", hashlib.md5(converted).hexdigest())
    if "--reference" in sys.argv:
        # the edge of the figure, inside and outside it is always 1 and 0
        values = np.round(reference(sys.argv[1]) * 1000).astype(int)
        rows, columns = np.nonzero((values > 100) & (values < 900))
        print("x, y, thousandths:")
        for i in range(0, len(rows), len(rows) // 40):
            print("(%d, %d, %d)," % (columns[i], rows[i], values[rows[i], columns[i]]), end=" ")
        print()
