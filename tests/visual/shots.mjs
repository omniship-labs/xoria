/**
 * The screens the visual tests capture. Add a shot here to cover a new screen.
 *
 *   name     file name stem (screenshots/<viewport>-<name>.png)
 *   about    one line for the PR comment
 *   steps    what to do after the game has loaded, before the screenshot:
 *            { wait: ms } or { click: [x, y] } (fractions of the canvas size,
 *            so they work at every viewport) or { key: 'Enter' }
 *
 * Shots past the title screen assume play mode 1's screens; until those are
 * on main, a click lands on nothing and the shot shows the title again.
 *
 * A fresh browser opens on First open (the player's name); Enter presses its
 * Play, which has focus, and goes on to the title.
 */
const PAST_NAME = [{ wait: 3000 }, { key: 'Enter' }, { wait: 1000 }];

export const SHOTS = [
  {
    name: 'first-open',
    about: 'First open: what should friends call you?',
    steps: [{ wait: 3000 }],
  },
  {
    name: 'title',
    about: 'Title screen after naming the player',
    steps: [...PAST_NAME],
  },
  {
    name: 'new-game',
    about: 'New game screen after pressing Play',
    steps: [...PAST_NAME, { click: { desktop: [0.415, 0.89], phone: [0.256, 0.905] } }, { wait: 2000 }],
  },
  {
    name: 'nearby',
    about: 'A friend nearby, from New game (nobody close by in the test)',
    steps: [
      ...PAST_NAME,
      { click: { desktop: [0.415, 0.89], phone: [0.256, 0.905] } },
      { wait: 2000 },
      { click: { desktop: [0.694, 0.362], phone: [0.488, 0.379] } },
      { wait: 1000 },
    ],
  },
  {
    name: 'settings',
    about: 'Settings after pressing the gear on the title',
    steps: [...PAST_NAME, { click: { desktop: [0.63, 0.89], phone: [0.867, 0.905] } }, { wait: 1000 }],
  },
  {
    name: 'explore',
    about: 'Explore after pressing Explore on the title: free flight with Back and the photo button',
    steps: [...PAST_NAME, { click: { desktop: [0.535, 0.89], phone: [0.6, 0.905] } }, { wait: 3000 }],
  },
];
