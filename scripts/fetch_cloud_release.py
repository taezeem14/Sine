import urllib.request
import urllib.parse
import urllib.error
import json
import sys
import os
import time
import shutil


class _StripAuthRedirectHandler(urllib.request.HTTPRedirectHandler):
    """Strip Authorization header when following cross-host redirects (e.g. GitHub -> CDN)."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        new_req = super().redirect_request(req, fp, code, msg, headers, newurl)
        if new_req is not None:
            old_host = urllib.parse.urlparse(req.full_url).hostname
            new_host = urllib.parse.urlparse(new_req.full_url).hostname
            if old_host != new_host:
                for hdr in list(new_req.headers.keys()):
                    if hdr.lower() == 'authorization':
                        new_req.remove_header(hdr)
        return new_req


def get_token():
    token = os.environ.get('GITHUB_TOKEN')
    if not token:
        try:
            import subprocess
            url = subprocess.check_output(['git', 'config', 'remote.origin.url'], text=True).strip()
            if 'x-access-token:' in url:
                token = url.split('x-access-token:')[1].split('@')[0]
        except Exception:
            pass
    return token


def download_file(opener, url, dest, headers=None):
    req = urllib.request.Request(url, headers=dict(headers or {}))
    with opener.open(req, timeout=120) as resp, open(dest, 'wb') as out:
        while True:
            chunk = resp.read(1024 * 128)
            if not chunk:
                break
            out.write(chunk)


def main():
    tag = sys.argv[1] if len(sys.argv) > 1 else 'v1.4.10'
    if not tag.startswith('v'):
        tag = 'v' + tag

    api_url = f'https://api.github.com/repos/taezeem14/Sine/releases/tags/{tag}'
    token = get_token()
    headers = {'User-Agent': 'Sine-Release-Fetcher'}
    if token:
        headers['Authorization'] = f'token {token}'

    opener = urllib.request.build_opener(_StripAuthRedirectHandler())

    print(f"Checking GitHub Actions Cloud CI/CD release for tag: {tag}...", flush=True)

    max_retries = 60
    delay = 12
    for attempt in range(1, max_retries + 1):
        try:
            # Create a fresh Request on every attempt (urllib mutates proxy/host fields on reuse).
            req = urllib.request.Request(api_url, headers=dict(headers))
            with opener.open(req, timeout=30) as resp:
                if resp.status == 200:
                    data = json.loads(resp.read().decode('utf-8'))
                else:
                    time.sleep(delay)
                    continue
                assets = data.get('assets', [])

                apk_url = None
                apk_name = None
                for a in assets:
                    name = a.get('name', '')
                    if name.endswith('.apk'):
                        apk_url = a.get('browser_download_url')
                        apk_name = name
                        break

                if apk_url:
                    dest = os.path.join(os.getcwd(), f"Sine-{tag}.apk")
                    print(f"Found Cloud Release APK: {apk_name}", flush=True)
                    print(f"Downloading from {apk_url} to {dest}...", flush=True)
                    download_file(opener, apk_url, dest, headers={'User-Agent': 'Sine-Release-Fetcher'})
                    size_mb = os.path.getsize(dest) / (1024 * 1024)
                    print(f"[SUCCESS] Downloaded {dest} ({size_mb:.2f} MB)", flush=True)

                    alt_dest = os.path.join(os.getcwd(), 'build', 'app', 'outputs', 'flutter-apk', f"Sine-{tag}.apk")
                    os.makedirs(os.path.dirname(alt_dest), exist_ok=True)
                    try:
                        shutil.copy2(dest, alt_dest)
                    except Exception:
                        pass
                    return 0
                else:
                    print(f"[{attempt}/{max_retries}] Release {tag} is draft/created, but APK asset not uploaded yet. Retrying in {delay}s...", flush=True)
        except urllib.error.HTTPError as e:
            if e.code == 404:
                print(f"[{attempt}/{max_retries}] Release {tag} not published yet (Cloud CI/CD is currently compiling). Retrying in {delay}s...", flush=True)
            else:
                print(f"[{attempt}/{max_retries}] HTTP Error {e.code}: {e.reason}", flush=True)
        except Exception as e:
            print(f"[{attempt}/{max_retries}] Error: {e}", flush=True)

        time.sleep(delay)

    print("Timed out waiting for GitHub Actions cloud release APK.", flush=True)
    return 1


if __name__ == '__main__':
    sys.exit(main())
