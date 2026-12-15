// The test plugin's descriptor symbol (R-08, LETO's lane, under D-67's solo
// deviation).
//
// WHY A UNIQUELY NAMED SYMBOL: two Vamp plugins linked into one binary
// would both export `vampGetPluginDescriptor`, and the linker would keep
// only one of them.  A statically linked plugin therefore exports
// `vampGetPluginDescriptor_<plugin>`; the registry points at that name.
// (The plugin ALSO exports the generic `vampGetPluginDescriptor`, so the
// out-of-tree measurement harness can load it as an ordinary shared object
// and the SDK's reference host can `dlopen` it.)

#ifndef PITCHNOTES_PITCH_TEST_PLUGIN_H
#define PITCHNOTES_PITCH_TEST_PLUGIN_H

#ifdef __cplusplus
extern "C" {
#endif

/// The test plugin's descriptor — the plugin's `index` 0 is the only
/// plugin in this library.
const VampPluginDescriptor* vampGetPluginDescriptorPitchNotesTest(unsigned int hostApiVersion,
                                                                 unsigned int index);

#ifdef __cplusplus
}
#endif

#endif // PITCHNOTES_PITCH_TEST_PLUGIN_H
