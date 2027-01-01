#include "focus-bridge.hpp"
namespace hics::focus {
static Repair repair = nullptr;
void subscribe(Repair callback) { repair = callback; }
void lost(const PHLWINDOW& window) { if (repair) repair(window); }
}
