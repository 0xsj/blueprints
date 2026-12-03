# Captures

`capture.gd` renders a scene in a window and saves what is on it. Three
things about the machine it runs on change the result.

## The window may be resized

A window manager that tiles or snaps windows can resize the capture window
some frames after it opens. A capture of more than about thirty frames here
often came out tall and narrow. The tool waits for the size to settle, so the
picture is whole, but it is the wrong shape, and a camera framed for the
first size is not framed for the second. Keep captures short when the shape
matters, and do not read a layout fault into a picture whose size is not the
project's.

## Losing focus pauses the game

The shell pauses when the app loses focus, as it should on a phone. A capture
that does a long piece of work in one frame, such as playing 2,400 ticks,
can lose focus while it does, and the picture is of the pause screen. Do less
in the capture, or try again.

## Taps are in viewport units

`--tap=X,Y` is in the project's own units, whatever size the window turned
out, so taps still land after a resize. Three taps fit in the first thirty
frames.
