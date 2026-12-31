GUNPOINT ORDERS
===============

Version 1.2


WHAT IT IS
----------

Aim a gun at somebody and tell them what to do. They put their hands up,
drop to their knees and beg, with their own voices. It works on adults
you meet, not on the main story characters.

For OFFLINE story mode only.


WHAT YOU NEED FIRST
-------------------

  - GTA VI, build 1.0.2.1, running with LMB (LarpMoreBetter) 0.9.1
  - VISE 1.2.1, already installed

These are the versions it was made for. Other versions may work, but
nobody has tried them.


HOW TO INSTALL
--------------

  1. On GitHub, open this project, click "Releases" on the right and
     download the .zip file of the newest version.
  2. Close the game.
  3. Unzip the file.
  4. Open your game folder. It is the one with larp.exe in it. VISE has
     already made a folder called "scripts" there.
  5. Copy the "scripts" folder from the zip into the game folder.
     Do not delete the old "scripts" folder: VISE needs what is in it.
     If Windows asks, choose to replace the files.
  6. Start the game and load your save.

These files must be there in the end:

  scripts\gunpoint_orders.luau
  scripts\lib\gunpoint_orders_data.luau
  scripts\lib\gunpoint_orders_people.luau

Nothing goes into the "plugins" folder.


HOW TO USE IT
-------------

Aim at somebody on foot, then:

  tap T   (controller: D-pad up)    intimidate them
  hold T  (controller: D-pad up)    a small menu with every order

The orders: Intimidate, Hands up, On your knees, Beg for your life, Lie
face down, Threaten again, Turn around, Walk ahead of me, Follow me, Drop
your weapon, Hand over your money, Be quiet, You can talk, Stay there and
Let them go.

Settings: F7 (the shared Mods list), or the IVY menu (F6) if you have it.
You can change the buttons, the voices and how often people obey.


UPDATE
------

Close the game and copy the new "scripts" folder over the old one.
Your settings stay: they are in scripts\.data in the game folder.


REMOVE
------

Close the game and delete:

  scripts\gunpoint_orders.luau
  scripts\lib\gunpoint_orders_data.luau
  scripts\lib\gunpoint_orders_people.luau

If you also use Melee Moves, keep gunpoint_orders_people.luau: that mod
needs it.


YOUR SETTINGS
-------------

They are in scripts\.data\gunpoint_orders.json in the game folder. The
folder "my-save" in this project has a copy from the day of the backup.


IF SOMETHING DOES NOT WORK
--------------------------

  Nothing happens in the game
    Look for scripts\scripts in your game folder. If it is there, the
    folder was copied one level too deep: move the files up.

  Something else
    Open vise.log in your game folder and search for "gunpoint_orders".
    The reason is usually there.


CREDITS
-------

VISE, LMB and GTA VI belong to their own makers and are not included.
