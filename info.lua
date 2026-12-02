BuildVersion = "1.0.0.1" -- updated by the compiler
PluginName = "Expert Power Control" -- also names the compiled .qplug file, see plugincompile/*.cmd
PluginInfo = {
  Name = "Gude~" .. PluginName .. " v" .. BuildVersion, -- preferred format is "manufacturer~plugin name version"
  Version = BuildVersion,
  Id = "740a7de6-f44a-483a-81a6-f0cb666dc098", -- replaced with a new GUID by the first build
  Author = "Viscon GmbH",
  Description = "Controls the outlets of a Gude Expert Power Control over HTTP: All On, All Off and single ports.",
  Manufacturer = "Gude",
}
