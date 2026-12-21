//
// © 2026-present https://github.com/cengiz-pz
//

#ifndef qr_plugin_h
#define qr_plugin_h

#import <Foundation/Foundation.h>

#include "core/object/class_db.h"
#include "core/object/object.h"

@class QR;

extern const String TEMPLATE_READY_SIGNAL;
// TODO: Declare all signals

// Notes for plugin authors targeting Godot 4.8+:
// - GDCLASS types are no longer copy-assignable (the macro deletes operator=).
//   Keep engine objects behind pointers, as this singleton does; never assign one
//   Object-derived instance to another.
// - The memdelete_notnull() macro was removed. memdelete() now ignores nullptr,
//   so guard with a plain null check or call memdelete() directly.
class QRPlugin : public Object {
	GDCLASS(QRPlugin, Object);

private:
	static QRPlugin *instance; // Singleton instance

	static void _bind_methods();

public:
	Dictionary generate_qr(String uri, int size, int foreground, int background);
	void scan_qr(Dictionary imageDict);

	QRPlugin();
	~QRPlugin();
};

#endif /* qr_plugin_h */
