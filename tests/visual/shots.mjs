/**
 * The screens the visual tests capture, in the order one game visits them.
 * Add a shot here to cover a new screen.
 *
 *   name     file name stem (screenshots/<viewport>-<name>.png)
 *   about    one line for the PR comment
 *   steps    what to do after the previous shot, before this one:
 *            { wait: ms } or { click: [x, y] } (fractions of the canvas size,
 *            so they work at every viewport) or { key: 'Enter' }
 *
 * Each viewport loads the game once and walks through the shots in order:
 * a shot starts where the one before it left off. CI draws the game in
 * software at a few seconds a frame, and starting it takes one to two
 * minutes, so loading it afresh for every shot ran the job past its limit.
 * Put a new shot where its screen is easy to reach, and leave the screen
 * the next shot expects (Escape goes back from Settings, Achievements and
 * Explore).
 *
 * A fresh browser opens on First open (the player's name); Enter presses its
 * Play, which has focus, and goes on to the title.
 */
const PLAY = { desktop: [0.415, 0.89], phone: [0.256, 0.905] };
const EXPLORE = { desktop: [0.535, 0.89], phone: [0.6, 0.905] };
const TROPHY = { desktop: [0.604, 0.89], phone: [0.74, 0.905] };
const GEAR = { desktop: [0.654, 0.89], phone: [0.867, 0.905] };
const NEARBY = { desktop: [0.694, 0.362], phone: [0.488, 0.379] };

export const SHOTS = [
  {
    name: 'first-open',
    about: 'First open: what should friends call you?',
    steps: [{ wait: 3000 }],
  },
  {
    name: 'title',
    about: 'Title screen after naming the player',
    steps: [{ key: 'Enter' }, { wait: 1000 }],
  },
  {
    name: 'settings',
    about: 'Settings after pressing the gear on the title',
    steps: [{ click: GEAR }, { wait: 1000 }],
  },
  {
    name: 'achievements',
    about: 'Achievements after pressing the trophy on the title',
    steps: [{ key: 'Escape' }, { wait: 1000 }, { click: TROPHY }, { wait: 1000 }],
  },
  {
    name: 'explore',
    about: 'Explore after pressing Explore on the title: free flight with Back and the photo button',
    steps: [{ key: 'Escape' }, { wait: 1000 }, { click: EXPLORE }, { wait: 3000 }],
  },
  {
    name: 'new-game',
    about: 'New game screen after pressing Play',
    steps: [{ key: 'Escape' }, { wait: 2000 }, { click: PLAY }, { wait: 2000 }],
  },
  {
    name: 'nearby',
    about: 'A friend nearby, from New game (nobody close by in the test)',
    steps: [{ click: NEARBY }, { wait: 1000 }],
  },
];
