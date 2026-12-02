set pagination off
handle SIGSEGV stop print pass
handle SIGBUS stop print pass
handle SIGILL SIGABRT stop print pass
handle SIGUSR1 SIGUSR2 SIGPIPE SIGALRM SIGCHLD SIG34 SIG35 nostop noprint pass
continue
while ($_siginfo.si_signo != 4 && $_siginfo.si_signo != 6 && $rdi != 0 && $_thread != 1)
  continue
end
info registers
p $_siginfo._sifields._sigfault.si_addr
thread
info proc mappings
x/96gx $rsp
x/8i $rip-0x18
x/3i *(long*)($rsp+24) - 0x2a
