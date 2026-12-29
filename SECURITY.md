# Security Policy

## Supported Versions

| Version | Blood Toolchain | Supported |
| --- | --- | --- |
| `1.1.x` | `0.0.26` | Yes |
| `1.0.x` | `0.0.25` | Security fixes only |

## Reporting a Vulnerability

Please do **not** open a public issue for security vulnerabilities.

Report vulnerabilities privately through GitHub Security Advisories:
https://github.com/poise52/bloody-metal/security/advisories/new

Include:

- Affected package (`metal` or `metal_window`) and version/commit
- macOS version, Apple Silicon chip, and Blood toolchain version
- Minimal reproduction steps or crash/sanitizer log
- Impact assessment if known

You can expect an initial response within 7 days. Once confirmed, a fix will be prepared and released as a patch version.

## Scope Notes

`metal` and `metal_window` link native Objective-C ARC shims against Apple's `Metal`, `Foundation`, `QuartzCore`, `AppKit`, `IOSurface`, and `CoreFoundation` frameworks via Blood FFI (`allow_ffi: true`). Issues involving memory safety, handle lifetime, bounds validation, or integer overflow in the shims are in scope.
