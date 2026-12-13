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
 */
export const SHOTS = [
  {
    name: 'title',
    about: 'Title screen after loading',
    steps: [{ wait: 3000 }],
  },
  {
    name: 'new-game',
    about: 'New game screen after pressing Play',
    steps: [{ wait: 3000 }, { click: { desktop: [0.415, 0.89], phone: [0.256, 0.905] } }, { wait: 2000 }],
  },
  {
    name: 'settings',
    about: 'Settings after pressing the gear on the title',
    steps: [{ wait: 3000 }, { click: { desktop: [0.63, 0.89], phone: [0.867, 0.905] } }, { wait: 1000 }],
  },
];
