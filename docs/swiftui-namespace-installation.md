# Mounted namespace identities

Custom struct views with direct Namespace fields now receive a typed namespace-hosting controller. It uses the bounded stored-field reflection SPI to validate the exact Namespace field type, alignment and offset/size bounds. A copy of the view receives stable Int-backed namespace identifiers before its body is evaluated; unrelated fields and original unmounted values are not changed. Different namespace fields have different identifiers.

The controller retains identifiers by field offset across updates and child replacements. Dismantling clears its identities and child mount. Namespace getters outside installed view bodies keep their native fresh-identity behavior. Field installation is limited to direct Namespace fields in custom struct views; nested property wrappers and class view fields are not installed.

Native SDK and owned fixtures verify repeated mounted reads share an identity, distinct fields differ, updates preserve identity, and unmounted copies remain independent. The owned fixture additionally checks dismantle/reinstall allocates new identities and source ownership releases after its host is destroyed. Reflection does not traverse instance data or modify metadata.
