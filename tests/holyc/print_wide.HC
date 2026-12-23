// a Print format past 64 bits stops the program with its reason
I64 x = 5;
"fmt %h?d\n", x;
"fmt %h-24d\n", x;
"fmt never shown\n";
