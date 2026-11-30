class_name NoneProvider
extends BaseProvider
## Yapay zekâ kapalı. Brain bu durumda paketteki hazır cümleleri kullanır.


func chat(_brain: Node, _system: String, _messages: Array, _opts: Dictionary) -> Dictionary:
	return fail(Lang.t("Yapay zekâ kapalı."))
