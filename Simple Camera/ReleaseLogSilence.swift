// In Release i `print` di debug dell'app non scrivono nulla: la funzione locale oscura
// `Swift.print` in tutto il modulo. Nuovo codice della fotocamera: usare `camLog`.
#if !DEBUG
@inline(__always)
func print(_ items: Any..., separator: String = " ", terminator: String = "\n") {}
#endif
