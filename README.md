# Warframe-Issues

Public repository for Warframe bug report screenshots with original EXIF/F6 metadata preserved byte-for-byte.

All screenshots in this folder are ignored by default via `.gitignore` so unrelated local captures are never uploaded accidentally.

## Quick Add

1. **Drag and drop** any image in this folder onto `add-image.bat`.
2. **Double-click** `add-image.bat` to pick the newest screenshot (or type a filename) and enter a commit message.
3. **Command line**:
   - Specific file: `.\add-image.bat Warframe0174.jpg "Short bug description"`
   - Newest screenshot: `.\add-image.bat -Latest "Short bug description"`

The script force-adds the selected image, commits and pushes it to `main`, and copies the direct `https://raw.githubusercontent.com/...` URL to your clipboard.

## Embedding on the Warframe Forums

In the Warframe forum post editor, click **Insert image from URL** and paste the copied `https://raw.githubusercontent.com/...` URL.
