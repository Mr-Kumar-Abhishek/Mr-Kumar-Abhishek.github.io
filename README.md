[![Gitpod Ready-to-Code](https://img.shields.io/badge/Gitpod-Ready--to--Code-blue?logo=gitpod)](https://gitpod.io/#https://github.com/Mr-Kumar-Abhishek/Mr-Kumar-Abhishek.github.io) 

# Mr-Kumar-Abhishek.github.io

## Web, Legacy Protocols & Text-Browser Testing

The `.` web artifacts support modern responsive browsers (`128×160` through `1920×1080`) with strict `Content-Security-Policy` & `Referrer-Policy` headers, as well as legacy standards:

- **HTML5**: `./index.html` (responsive CSS + WAP 2.0 `HandheldFriendly` / `MobileOptimized` meta tags)
- **HTML 4.01 Transitional**: `./html4.html` (zero JavaScript, strict CSP)
- **HTML 3.2 Final**: `./html3.html` (zero CSS, zero JavaScript, classic table layout)
- **WAP 1.1 (WML)**: `index.wml`

### Update Package Manager & Install Text Browsers

- **Debian / Ubuntu** (also used in GitHub Actions CI):
  ```bash
  sudo apt-get update && sudo apt-get upgrade -y && sudo apt-get install -y lynx links elinks w3m w3m-img
  ```
- **Alpine Linux**:
  ```bash
  sudo apk update && sudo apk upgrade && sudo apk add --no-cache lynx links elinks w3m w3m-image
  ```

### Timed Verification

```bash
START_TS=$(date +%s)
test -x /usr/lib/w3m/w3mimgdisplay || find /usr/lib -name w3mimgdisplay | grep -q w3mimgdisplay
for f in index.html html4.html html3.html; do
  T0=$(date +%s%3N)
  lynx -dump -nolist -width=80 "$f" | head -n 5
  links -dump -width 80 "$f" | head -n 5
  elinks -dump -dump-width 80 -no-references "$f" | head -n 5
  w3m -dump -cols 80 "$f" | head -n 5
  T1=$(date +%s%3N)
  echo "Verified $f in $((T1 - T0)) ms"
done
python3 -c "import xml.etree.ElementTree as ET; ET.parse('index.wml')"
echo "Total elapsed: $(($(date +%s) - START_TS))s"
```
