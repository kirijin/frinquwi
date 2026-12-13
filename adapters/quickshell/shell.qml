import Quickshell
import QtQuick

// Standalone Quickshell profile (proof-of-port bar):
//   quickshell -c frinquwi
// If Quickshell already runs as your main shell, do not run this
// profile alongside it — instantiate QuotaWidget in your own bar
// layout instead.
Scope {
    QuotaWidget {}
}
