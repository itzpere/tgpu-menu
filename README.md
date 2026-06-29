# Custom tinyLinux Environment Management Script

An interactive configuration and navigation utility shell script designed for optimizing workspace automation and directory mapping in highly specialized modular `tinyLinux` setups.

> [!IMPORTANT]
> **This repository contains ONLY open-source automation shell scripts (`.sh`).** It does not distribute, host, modify, or package any third-party proprietary binaries, copyrighted diagnostic tools, software frameworks, or firmware files.

## Project Scope & Purpose
This project is developed exclusively for **educational, academic research, and personal administrative purposes**. It demonstrates how shell-based terminal menus can streamline environment mapping, file management, and hardware query parameters within compact, custom Linux distributions. 

Any configuration options provided inside the script are intended as variable templates for users managing their own locally acquired, licensed environments.

## Legal Disclaimer & Non-Affiliation
* **No Affiliation:** This repository is entirely independent and has no official, unofficial, commercial, or non-commercial affiliation with NVIDIA Corporation or any hardware/software manufacturing entities mentioned within the codebase.
* **No Software Distribution:** All proprietary diagnostic testing suites, binary executables (`mods`, `mats`, `modsinit`, etc.), or system scripts mentioned or referenced conceptually by this configuration framework are entirely absent from this repository. Users must independently supply, license, and maintain their own assets legally.
* **As-Is Basis (No Liability):** This code is provided "as-is" without warranty of any kind, express or implied. Under no circumstances shall the author be held liable for any data loss, hardware instability, component stress, or legal non-compliance resulting from the direct or indirect use, modification, or configuration of these scripts. Use entirely at your own risk.

---

## Features
* **Environment Directory Browser:** Dynamically parses subdirectories to allow quick workspace switching without breaking terminal paths.
* **Modular Presets:** Simplifies argument structuring for automated internal workflows.
* **Automated Log Rotation:** Tracks and organizes standard output history directly inside isolated session log directories.

## Prerequisites
* A working installation of `tinyLinux` or equivalent minimal POSIX environment.
* Standard terminal access with a functional command-line interactive shell (`bash`).

## Usage
1. Download this repository.
2. Copy/paste into the root directory of your active workspace partition (e.g., your bootable USB device partition).
3. Ensure executable permissions are granted:
   ```bash
   chmod +x launcher.sh