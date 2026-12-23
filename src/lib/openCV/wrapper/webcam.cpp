/* UltraStar WorldParty - Karaoke Game
 *
 * UltraStar WorldParty is the legal property of its developers, whose names
 * are too numerous to list here. Please refer to the COPYRIGHT.txt file
 * distributed with this source distribution.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <http://www.gnu.org/licenses/>.
 */

/*
 * The game was written for the C interface of OpenCV 2.1, which was removed
 * from later versions. This library offers the few functions of it that are
 * used by the webcam code (see UWebcam.pas), based on the C++ interface of
 * OpenCV 3, 4 and 5. It is used on Linux and macOS only.
 *
 * No exception may leave these functions. An operation that fails leaves the
 * destination image unchanged.
 */

#include <chrono>
#include <cstdlib>
#include <cstring>
#include <new>
#include <thread>

#include <opencv2/core.hpp>
#include <opencv2/imgproc.hpp>
#include <opencv2/videoio.hpp>

#define API extern "C" __attribute__((visibility("default")))

/* Has to match IplImage in opencv_types.pas (packed on all platforms). */
#pragma pack(push, 1)
struct Image {
  int nSize;
  int ID;
  int nChannels;
  int alphaChannel;
  int depth; /* only 8 (unsigned bytes) is supported */
  char colorModel[4];
  char channelSeq[4];
  int dataOrder;
  int origin;
  int align;
  int width;
  int height;
  void *roi;
  void *maskROI;
  void *imageId;
  void *tileInfo;
  int imageSize;
  void *imageData;
  int widthStep;
  int BorderMode[4];
  int BorderConst[4];
  char *imageDataOrigin;
};
#pragma pack(pop)

struct Size {
  int width;
  int height;
};

struct Scalar {
  double val[4];
};

struct Capture {
  cv::VideoCapture device;
  cv::Mat frame;
  Image *image = nullptr; /* the last frame, owned by the capture */
};

static cv::Mat wrap(const Image *image) {
  if (image == nullptr || image->imageData == nullptr)
    CV_Error(cv::Error::StsNullPtr, "no image");
  return cv::Mat(image->height, image->width, CV_8UC(image->nChannels),
                 image->imageData, image->widthStep);
}

/* Runs an operation that writes its result to dst. OpenCV allocates a new
 * matrix if size or type do not match, copy the result back in this case. */
template <typename Operation> static void apply(Image *dst, Operation op) {
  try {
    cv::Mat target = wrap(dst);
    cv::Mat result = target;
    op(result);
    if (result.data != target.data && result.size() == target.size() &&
        result.type() == target.type())
      result.copyTo(target);
  } catch (...) {
  }
}

API Image *worldparty_cvCreateImage(Size size, int depth, int channels) {
  if (depth != 8 || channels < 1 || channels > 4 || size.width <= 0 ||
      size.height <= 0 || size.width > 32768 || size.height > 32768)
    return nullptr;
  Image *image = static_cast<Image *>(std::calloc(1, sizeof(Image)));
  if (image == nullptr)
    return nullptr;
  image->nSize = sizeof(Image);
  image->nChannels = channels;
  image->depth = depth;
  image->align = 4;
  image->width = size.width;
  image->height = size.height;
  image->widthStep = (size.width * channels + 3) & ~3;
  image->imageSize = image->widthStep * size.height;
  image->imageData = std::calloc(1, image->imageSize);
  image->imageDataOrigin = static_cast<char *>(image->imageData);
  if (image->imageData == nullptr) {
    std::free(image);
    return nullptr;
  }
  return image;
}

API void worldparty_cvReleaseImage(Image **image) {
  if (image == nullptr || *image == nullptr)
    return;
  std::free((*image)->imageData);
  std::free(*image);
  *image = nullptr;
}

API Image *worldparty_cvCloneImage(const Image *image) {
  if (image == nullptr)
    return nullptr;
  Image *copy = worldparty_cvCreateImage(Size{image->width, image->height}, image->depth,
                              image->nChannels);
  if (copy != nullptr)
    std::memcpy(copy->imageData, image->imageData, image->imageSize);
  return copy;
}

API void worldparty_cvCvtColor(const Image *src, Image *dst, int code) {
  /* the values of the conversion codes are the same in all versions */
  apply(dst, [&](cv::Mat &out) { cv::cvtColor(wrap(src), out, code); });
}

API void worldparty_cvEqualizeHist(const Image *src, Image *dst) {
  apply(dst, [&](cv::Mat &out) { cv::equalizeHist(wrap(src), out); });
}

API void worldparty_cvNot(const Image *src, Image *dst) {
  apply(dst, [&](cv::Mat &out) { cv::bitwise_not(wrap(src), out); });
}

API void worldparty_cvAbsDiff(const Image *src1, const Image *src2, Image *dst) {
  apply(dst,
        [&](cv::Mat &out) { cv::absdiff(wrap(src1), wrap(src2), out); });
}

API void worldparty_cvAddS(const Image *src, Scalar value, Image *dst, const Image *) {
  apply(dst, [&](cv::Mat &out) {
    cv::add(wrap(src),
            cv::Scalar(value.val[0], value.val[1], value.val[2], value.val[3]),
            out);
  });
}

API void worldparty_cvFlip(const Image *src, Image *dst, int mode) {
  apply(dst != nullptr ? dst : const_cast<Image *>(src),
        [&](cv::Mat &out) { cv::flip(wrap(src).clone(), out, mode); });
}

API double worldparty_cvThreshold(const Image *src, Image *dst, double threshold,
                       double maximum, int type) {
  double result = 0;
  apply(dst, [&](cv::Mat &out) {
    result = cv::threshold(wrap(src), out, threshold, maximum, type);
  });
  return result;
}

API void worldparty_cvDilate(const Image *src, Image *dst, void *, int iterations) {
  apply(dst, [&](cv::Mat &out) {
    cv::dilate(wrap(src), out, cv::Mat(), cv::Point(-1, -1), iterations);
  });
}

API void worldparty_cvErode(const Image *src, Image *dst, void *, int iterations) {
  apply(dst, [&](cv::Mat &out) {
    cv::erode(wrap(src), out, cv::Mat(), cv::Point(-1, -1), iterations);
  });
}

/* only the type CV_BLUR (1), a simple box filter, is used */
API void worldparty_cvSmooth(const Image *src, Image *dst, int, int size1, int size2,
                  double, double) {
  apply(dst, [&](cv::Mat &out) {
    cv::blur(wrap(src), out, cv::Size(size1, size2 > 0 ? size2 : size1));
  });
}

API void worldparty_cvCanny(const Image *src, Image *dst, double threshold1,
                 double threshold2, int aperture) {
  apply(dst, [&](cv::Mat &out) {
    cv::Canny(wrap(src), out, threshold1, threshold2, aperture);
  });
}

API Capture *worldparty_cvCreateCameraCapture(int index) {
  Capture *capture = nullptr;
  try {
    capture = new Capture;
    /* The menu offers the first two cameras only. Any other device file,
     * video file or URL can be given with this variable. */
    const char *source = std::getenv("WORLDPARTY_WEBCAM");
    bool opened = source != nullptr && *source != '\0'
                      ? capture->device.open(source)
                      : capture->device.open(index);
    if (opened && capture->device.isOpened())
      return capture;
  } catch (...) {
  }
  delete capture;
  return nullptr;
}

API void worldparty_cvReleaseCapture(Capture **capture) {
  if (capture == nullptr || *capture == nullptr)
    return;
  try {
    worldparty_cvReleaseImage(&(*capture)->image);
    delete *capture;
  } catch (...) {
  }
  *capture = nullptr;
}

API int worldparty_cvSetCaptureProperty(Capture *capture, int property, double value) {
  try {
    if (capture != nullptr)
      return capture->device.set(property, value) ? 1 : 0;
  } catch (...) {
  }
  return 0;
}

/* The returned image belongs to the capture and is valid until the next call */
API Image *worldparty_cvQueryFrame(Capture *capture) {
  try {
    if (capture != nullptr && capture->device.read(capture->frame) &&
        !capture->frame.empty() && capture->frame.type() == CV_8UC3) {
      const cv::Mat &frame = capture->frame;
      Image *&image = capture->image;
      if (image == nullptr || image->width != frame.cols ||
          image->height != frame.rows) {
        worldparty_cvReleaseImage(&image);
        image = worldparty_cvCreateImage(Size{frame.cols, frame.rows}, 8, 3);
      }
      if (image != nullptr) {
        cv::Mat target = wrap(image);
        frame.copyTo(target);
      }
      return image;
    }
  } catch (...) {
  }
  /* The caller asks for the next frame at once. Do not let it burn a whole
   * CPU core if the camera was unplugged. */
  std::this_thread::sleep_for(std::chrono::milliseconds(20));
  return nullptr;
}
