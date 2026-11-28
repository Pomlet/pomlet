set pagination off
handle SIGSEGV stop print pass
handle SIGBUS stop print pass
handle SIGUSR1 SIGUSR2 SIGPIPE SIGALRM SIGCHLD SIG34 SIG35 nostop noprint pass
continue
while ($rdi != 0 && $_thread != 1)
  continue
end
info registers rip rsp rdi rsi
thread
p/x *(long*)$rsp
p/x *(long*)($rbp+8)
x/8i $rip-0x18
x/4gx $rsp
x/3i *(long*)($rsp+24) - 0x2a
info proc mappings
