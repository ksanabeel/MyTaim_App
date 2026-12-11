import { Capacitor } from "@capacitor/core";

export const isNativePlatform = () => Capacitor.isNativePlatform();

export async function getCurrentPositionNative() {
  const { Geolocation } = await import("@capacitor/geolocation");
  const perm = await Geolocation.requestPermissions();
  if (perm.location !== "granted" && perm.coarseLocation !== "granted") {
    throw new Error("PERMISSION_DENIED");
  }
  return Geolocation.getCurrentPosition({
    enableHighAccuracy: true,
    timeout: 15000,
  });
}

export async function getStoredValue(key) {
  if (isNativePlatform()) {
    const { Preferences } = await import("@capacitor/preferences");
    const { value } = await Preferences.get({ key });
    return value;
  }
  return localStorage.getItem(key);
}

export async function setStoredValue(key, value) {
  if (isNativePlatform()) {
    const { Preferences } = await import("@capacitor/preferences");
    await Preferences.set({ key, value });
    return;
  }
  localStorage.setItem(key, value);
}

export async function copyToClipboard(text) {
  if (isNativePlatform()) {
    const { Clipboard } = await import("@capacitor/clipboard");
    await Clipboard.write({ string: text });
    return;
  }
  if (navigator.clipboard && navigator.clipboard.writeText) {
    await navigator.clipboard.writeText(text);
    return;
  }
  const textarea = document.createElement("textarea");
  textarea.value = text;
  textarea.style.position = "fixed";
  textarea.style.opacity = "0";
  document.body.appendChild(textarea);
  textarea.select();
  try {
    document.execCommand("copy");
  } finally {
    document.body.removeChild(textarea);
  }
}

export async function openExternalUrl(url) {
  if (isNativePlatform()) {
    const { Browser } = await import("@capacitor/browser");
    await Browser.open({ url });
    return;
  }
  window.open(url, "_blank", "noopener,noreferrer");
}

// Capture a DOM element as a high-res PDF, save it to the app cache and
// open the native share sheet (print / save / WhatsApp). Falls back to
// window.print() on web.
export async function printElementOrShare(element, fileName) {
  if (!isNativePlatform()) {
    window.print();
    return;
  }

  const [{ default: html2canvas }, { jsPDF }, { Filesystem, Directory }, { Share }] =
    await Promise.all([
      import("html2canvas"),
      import("jspdf"),
      import("@capacitor/filesystem"),
      import("@capacitor/share"),
    ]);

  const canvas = await html2canvas(element, {
    scale: 2,
    useCORS: true,
    backgroundColor: "#ffffff",
  });

  const pdf = new jsPDF({
    orientation: "portrait",
    unit: "pt",
    format: "a4",
  });
  const pageWidth = pdf.internal.pageSize.getWidth();
  const pageHeight = pdf.internal.pageSize.getHeight();
  const imgWidth = pageWidth - 40;
  const imgHeight = (canvas.height * imgWidth) / canvas.width;
  const imgData = canvas.toDataURL("image/jpeg", 0.95);

  let yOffset = 20;
  let remaining = imgHeight;
  if (remaining <= pageHeight - 40) {
    pdf.addImage(imgData, "JPEG", 20, 20, imgWidth, imgHeight);
  } else {
    // Split tall documents across pages
    let srcY = 0;
    while (remaining > 0) {
      const sliceHeight = Math.min(remaining, pageHeight - 40);
      const sliceCanvas = document.createElement("canvas");
      sliceCanvas.width = canvas.width;
      sliceCanvas.height = (sliceHeight * canvas.width) / imgWidth;
      const ctx = sliceCanvas.getContext("2d");
      ctx.fillStyle = "#ffffff";
      ctx.fillRect(0, 0, sliceCanvas.width, sliceCanvas.height);
      ctx.drawImage(
        canvas,
        0,
        (srcY * canvas.width) / imgWidth,
        canvas.width,
        (sliceHeight * canvas.width) / imgWidth,
        0,
        0,
        sliceCanvas.width,
        sliceCanvas.height,
      );
      if (srcY > 0) pdf.addPage();
      pdf.addImage(
        sliceCanvas.toDataURL("image/jpeg", 0.95),
        "JPEG",
        20,
        20,
        imgWidth,
        sliceHeight,
      );
      srcY += sliceHeight;
      remaining -= sliceHeight;
      yOffset = 0;
    }
  }

  const base64 = pdf.output("base64");
  const safeName = `${fileName.replace(/[^a-zA-Z0-9_-]/g, "_")}_${Date.now()}.pdf`;
  const result = await Filesystem.writeFile({
    path: safeName,
    data: base64,
    directory: Directory.Cache,
  });

  await Share.share({
    title: fileName,
    url: result.uri,
    dialogTitle: "مشاركة / طباعة المستند",
  });
}
