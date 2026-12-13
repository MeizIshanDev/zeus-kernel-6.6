# Building on your own PC

Same build as the GitHub workflow, on a Linux PC. Tested setup: Arch, 32 GB RAM.

## Once
```sh
sudo pacman -S --needed git curl python bc bison flex make openssl libelf pahole zip cpio rsync
git config --global user.name "your name"         # repo needs these
git config --global user.email "you@example.com"
git clone https://github.com/MeizIshanDev/zeus-kernel-6.6
```
`repo` is downloaded to `~/bin` by the script if it's missing (or install the AUR
package `repo`).

## Each build
```sh
cd zeus-kernel-6.6
git pull
scripts/build-local.sh build-6        # use the build name you were given
```
- Sources and the build cache go to `~/zeus66-work` (or give a folder as the second
  argument). The first build downloads several GB and needs about 60 GB free. Keep the
  folder: later builds reuse it and are much faster.
- At the end it prints the path of `out/zeus-6.6-<name>.zip` and its sha256. Send both.
  The zip has `payload/` (kernel, modules, device trees) and `logs/`.
- If it fails, send `~/zeus66-work/logs-<name>/` instead.

Nothing is flashed, uploaded or committed by the script.
