import { Upload } from "tus-js-client";

import type { VideoUpload } from "@/lib/types";

/** Upload from the browser using the provider's direct upload credentials. */
export function uploadDirect(
  credentials: VideoUpload,
  file: File,
  onProgress: (percent: number) => void,
): Promise<void> {
  if (credentials.protocol === "tus") {
    // https://docs.bunny.net/stream/tus-resumable-uploads
    return new Promise((resolve, reject) => {
      const upload = new Upload(file, {
        endpoint: credentials.upload_url,
        headers: credentials.headers,
        metadata: { filetype: file.type || "application/octet-stream", title: file.name },
        chunkSize: 64 * 1024 * 1024,
        retryDelays: [0, 1_000, 3_000, 5_000],
        // The lesson endpoint issues fresh credentials for each new upload.
        storeFingerprintForResuming: false,
        onProgress: (sent, total) => {
          if (total > 0) onProgress(Math.min(99, Math.round((sent / total) * 100)));
        },
        onError: reject,
        onSuccess: () => resolve(),
      });
      upload.start();
    });
  }
  return uploadMultipart(credentials.upload_url, credentials.fields, file, onProgress);
}

function uploadMultipart(
  url: string,
  fields: Record<string, string>,
  file: File,
  onProgress: (percent: number) => void,
): Promise<void> {
  return new Promise<void>((resolve, reject) => {
    const xhr = new XMLHttpRequest();
    const form = new FormData();
    for (const [key, value] of Object.entries(fields)) form.append(key, value);
    form.append("file", file); // must be the LAST field for S3 POST uploads
    xhr.upload.onprogress = (e) => {
      if (e.lengthComputable) onProgress(Math.min(99, Math.round((e.loaded / e.total) * 100)));
    };
    xhr.onload = () => (xhr.status >= 200 && xhr.status < 300 ? resolve() : reject(new Error(`HTTP ${xhr.status}`)));
    xhr.onerror = () => reject(new Error("network"));
    xhr.onabort = () => reject(new Error("aborted"));
    xhr.open("POST", url);
    xhr.send(form);
  });
}
