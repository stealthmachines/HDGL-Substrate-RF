# The ISO library

Precompiled ISOs that a stick can carry. Each one here has a line in
`release/LIBRARY.txt` (name, path, SHA-256, file, `ISOs`, what it is), and
that line is all the wizard needs: Install-Stick.ps1 and Burn-Stick.ps1 list
it, fetch it when it is ticked, check it, and put it in the stick's ISOs
folder, where rfos-self's F6 and rfOS's drop-iso find it in place.

An ISO of your own needs no line: put it in the `isos` folder beside
Burn-Stick.ps1 and it is offered too.
