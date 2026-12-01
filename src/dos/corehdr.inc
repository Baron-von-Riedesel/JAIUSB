
COREHDR struct
magic   dd ?         ;0
base    dd ?         ;4
bssstart dd ?        ;8
imgend  dd ?         ;12
init    dd ?         ;16
dos     dd ?         ;20
poll    dd ?         ;24
irq     dd ?         ;28
api     dd ?         ;32
shutdown dd ?        ;36
resume  dd ?         ;40
stktop  dd ?         ;44
filedone dd ?        ;48
        dd 3 dup (?)
COREHDR ends
