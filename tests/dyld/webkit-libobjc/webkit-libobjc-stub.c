// Link-time stand-in for WebKit in webkit-libobjc: it defines the libobjc
// symbols the program uses, so the linker records them as coming from WebKit.
char OBJC_EHTYPE_id[24];
void objc_begin_catch(void) {}
void objc_end_catch(void) {}
void objc_exception_throw(void) {}
void objc_msgSend(void) {}
