# Supported Variants

## Supported

This repo is written for:

- `Samsung Galaxy S10e Exynos`
- codename: `beyond0lte`
- architecture: `aarch64`
- SoC family: `Exynos 9820`

The most common target model is:

- `SM-G970F`

Other `beyond0lte` Exynos regional variants may behave similarly, but they still need to be treated as bring-up targets until verified.

## Explicitly Unsupported

- `Galaxy S10e Snapdragon` variants
- any carrier model with a locked or practically ununlockable bootloader
- any target that does not report `beyond0lte`
- any `beyond1lte` or `beyond2lte` device unless you intentionally adapt this repo for them

## Why Snapdragon Is Rejected

The project depends on:

- Samsung Exynos 9820 downstream kernel lineage
- Exynos-family recovery and boot assumptions
- nearby postmarketOS S10-family package references

Snapdragon S10e devices do not share the same practical Linux bring-up path here. Treat them as out of scope.

## Variant Validation Checklist

Before you flash anything, confirm:

1. `adb shell getprop ro.product.device` reports `beyond0lte`
2. `adb shell getprop ro.boot.hardware` or related props identify Samsung / Exynos hardware
3. the bootloader is unlockable
4. the device can enter Download Mode and Recovery Mode
5. you have the exact stock firmware package for your region on hand for recovery

## Host-Side Detection

Use [`scripts/detect-device.sh`](/Users/kefrulz/Desktop/Andr0VPS/scripts/detect-device.sh) to collect:

- connected state
- ADB presence
- recovery presence
- Download Mode visibility via Heimdall
- reported codename / model

