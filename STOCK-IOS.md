# Stock iOS runtime investigation

This branch uses the original package in this repository only. The existing DEB and main branch remain unchanged.

The workflow extracts the DEB without executing package scripts, inventories the application bundle and executable dependencies, and records signing metadata and launchers in an audit artifact. A successful workflow is a successful **static audit**, not a working stock-iOS port.

Target: iOS 27.0.1, with a normally signed application and an in-process runtime. The current rootless jailbreak package cannot be assumed to work after repackaging. Separate process launching, jailbreak paths, unavailable libraries and code signing must be addressed before an IPA is considered usable. No external Claude runtime is added.

No IPA is emitted by this audit workflow.
