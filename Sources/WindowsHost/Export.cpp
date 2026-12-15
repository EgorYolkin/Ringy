#define NOMINMAX
#include <windows.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Windows.Storage.Streams.h>
#include <winrt/Windows.Data.Pdf.h>
#include <winrt/Windows.Graphics.Imaging.h>
#include <winrt/Windows.Media.MediaProperties.h>
#include <winrt/Windows.Media.Transcoding.h>
#include <algorithm>
#include <thread>
#include "WindowsHost.h"

namespace {
using namespace winrt;
using namespace Windows::Storage;
using namespace Windows::Graphics::Imaging;
using namespace Windows::Media::MediaProperties;
using namespace Windows::Media::Transcoding;

void convert(std::wstring source, std::wstring target, std::wstring action) {
  auto file = StorageFile::GetFileFromPathAsync(source).get();
  auto slash = target.find_last_of(L"\\");
  auto folder = StorageFolder::GetFolderFromPathAsync(target.substr(0, slash + 1)).get();
  auto output = folder.CreateFileAsync(target.substr(slash + 1), CreationCollisionOption::FailIfExists).get();
  if (action == L"First 10s" || action == L"M4A" || action == L"MP4" || action == L"Mute") {
    auto profile = target.ends_with(L".m4a")
        ? MediaEncodingProfile::CreateM4a(AudioEncodingQuality::Medium)
        : MediaEncodingProfile::CreateMp4(VideoEncodingQuality::HD720p);
    if (action == L"Mute") profile.Audio(nullptr);
    MediaTranscoder transcoder;
    if (action == L"First 10s") transcoder.TrimStopTime(std::chrono::seconds(10));
    auto job = transcoder.PrepareFileTranscodeAsync(file, output, profile).get();
    if (!job.CanTranscode()) throw hresult_error(E_FAIL);
    job.TranscodeAsync().get();
    return;
  }
  auto stream = output.OpenAsync(FileAccessMode::ReadWrite).get();
  if (action == L"Page 1 PNG") {
    auto pdf = Windows::Data::Pdf::PdfDocument::LoadFromFileAsync(file).get();
    auto page = pdf.GetPage(0);
    page.RenderToStreamAsync(stream).get();
    page.Close();
  } else {
    auto input = file.OpenReadAsync().get();
    auto decoder = BitmapDecoder::CreateAsync(input).get();
    BitmapTransform transform;
    if (action == L"Half size") {
      transform.ScaledWidth(std::max(1u, decoder.PixelWidth()/2));
      transform.ScaledHeight(std::max(1u, decoder.PixelHeight()/2));
    }
    auto bitmap = decoder.GetSoftwareBitmapAsync(BitmapPixelFormat::Bgra8,
        BitmapAlphaMode::Straight, transform, ExifOrientationMode::RespectExifOrientation,
        ColorManagementMode::ColorManageToSRgb).get();
    BitmapPropertySet options;
    bool jpeg = target.ends_with(L".jpg");
    if (jpeg) options.Insert(L"ImageQuality", BitmapTypedValue(
        box_value(action == L"Shrink" ? 0.55f : 0.92f), Windows::Foundation::PropertyType::Single));
    auto encoder = BitmapEncoder::CreateAsync(jpeg ? BitmapEncoder::JpegEncoderId() :
        BitmapEncoder::PngEncoderId(), stream, options).get();
    encoder.SetSoftwareBitmap(bitmap);
    encoder.FlushAsync().get();
  }
  stream.Close();
}
}

int exportFile(const uint16_t *source, const uint16_t *target, const uint16_t *action) {
  // Blocking WinRT waits require an MTA, distinct from the OLE window thread.
  int result = 0;
  try {
    std::thread worker([&] {
      try {
        winrt::init_apartment();
        convert(reinterpret_cast<const wchar_t *>(source), reinterpret_cast<const wchar_t *>(target),
                reinterpret_cast<const wchar_t *>(action));
        winrt::uninit_apartment();
      } catch (...) { result = winrt::to_hresult().value; }
    });
    worker.join();
  } catch (...) { return E_FAIL; }
  return result;
}
