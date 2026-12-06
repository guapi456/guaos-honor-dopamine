# Pinned Store Input

`sileo-2.5.1.deb` is the unmodified Sileo package originally bundled by the
official Dopamine 3.0.13 source archive.

SHA-256: `8e3c90e5a7d32f4ca207a0ac30d3cfa8a13dca86a2b4e11cb3f9e5c68d7bc97a`

The license is preserved at
`Application/Dopamine/Resources/LICENSE_Sileo.md`.
`tools/prepare_store.py` validates this exact input, updates the product
identifiers and visible branding, and re-signs the resulting bundle on macOS.
The Swift module and nib ABI, background-task IDs, SILEO control-fd protocol,
repository URLs, and original author attribution are retained.
