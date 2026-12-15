// The STATIC plugin registry (R-08, LETO's lane, under D-67's solo
// deviation).
//
// WHY A STATIC REGISTRY: iOS forbids loading arbitrary dynamic code, so the
// SDK's `vamp-hostsdk/PluginLoader` (which `dlopen`s a plugin by name out
// of `VAMP_PATH`) cannot be the on-device path.  Instead, every plugin the
// app may run is COMPILED IN, and the registry hands the host its
// `vampGetPluginDescriptor` function pointer.
//
// A SYMBOL-NAME RULE: two plugins linked into one binary would both export
// the symbol `vampGetPluginDescriptor`, and the linker would collapse them
// into one.  So a statically linked plugin must export a UNIQUELY named
// descriptor function (`vampGetPluginDescriptor_<plugin>`), and the registry
// points at that name.  A plugin that only exports the generic name can
// still be used — it is loaded as a shared object by the out-of-tree
// measurement harness (R-09/R-10/R-11), never linked into the app.
//
// THE LICENCE VERDICT IS PART OF THE ENTRY: AGENTS §9 and D-68 §6 require
// the licence to be known BEFORE a plugin is ported, and an UNKNOWN licence
// is not shipped.  `distribution` is the verdict: "ship" (permissive),
// "personal" (copyleft — the personal build only, behind
// `PERSONAL_RESEARCH_STACK`) or "study" (never shipped).

#ifndef PITCHNOTES_VAMP_PLUGIN_REGISTRY_H
#define PITCHNOTES_VAMP_PLUGIN_REGISTRY_H

#include <cstddef>

#include "VampHost.h"

namespace pitchnotes {
namespace vamp {

/// The registry table — the plugins this build can run, in registry order.
///
/// - Parameter count: the number of entries.
/// - Returns: the table (never null; an empty build returns a table of
///   length 0).
const PluginRegistration* registryEntries(size_t* count);

} // namespace vamp
} // namespace pitchnotes

#endif // PITCHNOTES_VAMP_PLUGIN_REGISTRY_H
