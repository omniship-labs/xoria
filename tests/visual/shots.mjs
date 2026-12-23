/**
 * The screens the visual tests capture, grouped into routes.
 * Add a shot here to cover a new screen.
 *
 *   name     file name stem (screenshots/<viewport>-<name>.png)
 *   about    one line for the PR comment
 *   steps    what to do after the previous shot in its route (or after the
 *            game has loaded, for a route's first shot), before this one:
 *            { wait: ms } or { click: [x, y] } (fractions of the canvas size,
 *            so they work at every viewport) or { key: 'Enter' }
 *
 * Each route loads the game afresh and walks through its shots in order: a
 * shot starts where the one before it left off. CI runs every route in its
 * own job, side by side, because it draws the game in software at a few
 * seconds a frame: one game walking through every shot took about 16 minutes
 * per viewport, and each route takes about 4 to 7. Starting the game takes one to
 * two minutes, so a short side trip belongs in an existing route rather than
 * a new one. Put a new shot where its screen is easy to reach, and leave the
 * screen the next shot expects (Escape goes back from Settings, Achievements
 * and Explore).
 *
 * A fresh browser opens on the first game, with Wisp talking over the title
 * view; Escape skips it to First open (the player's name), where Enter presses
 * Play, which has focus, and goes on to the title. Routes after the first
 * start with that Escape and Enter.
 */
// How long to wait after a tap or key before the next step. Screens fade in
// and choices slide over a fifth of a second, and CI draws a frame only every
// few seconds, so a shorter wait can catch a screen before it has appeared.
const SETTLE = 3000;
const PLAY = { desktop: [0.415, 0.89], phone: [0.256, 0.905] };
const EXPLORE = { desktop: [0.535, 0.89], phone: [0.6, 0.905] };
const TROPHY = { desktop: [0.604, 0.89], phone: [0.74, 0.905] };
const GEAR = { desktop: [0.654, 0.89], phone: [0.867, 0.905] };
const NEARBY = { desktop: [0.694, 0.362], phone: [0.488, 0.379] };

// From the first game to the title at the start of a route. The wait stands in
// for the minute or so the title shot used to take before the next click,
// while the title settles in CI's software renderer.
const TO_TITLE = [{ key: 'Escape' }, { wait: SETTLE }, { key: 'Enter' }, { wait: 15000 }];

export const ROUTES = [
  [
    {
      name: 'first-game',
      about: 'The first game: Wisp says hello over the title view',
      steps: [{ wait: SETTLE }],
    },
    {
      name: 'first-open',
      about: 'First open, after skipping the first game: what should friends call you?',
      steps: [{ key: 'Escape' }, { wait: SETTLE }],
    },
    {
      name: 'title',
      about: 'Title screen after naming the player',
      steps: [{ key: 'Enter' }, { wait: SETTLE }],
    },
  ],
  [
    {
      name: 'settings',
      about: 'Settings after pressing the gear on the title',
      steps: [...TO_TITLE, { click: GEAR }, { wait: SETTLE }],
    },
    {
      name: 'achievements',
      about: 'Achievements after pressing the trophy on the title',
      steps: [{ key: 'Escape' }, { wait: SETTLE }, { click: TROPHY }, { wait: SETTLE }],
    },
  ],
  [
    {
      name: 'explore',
      about: 'Explore after pressing Explore on the title: free flight with Back and the photo button',
      steps: [...TO_TITLE, { click: EXPLORE }, { wait: 3000 }],
    },
  ],
  [
    {
      name: 'new-game',
      about: 'New game screen after pressing Play',
      steps: [...TO_TITLE, { click: PLAY }, { wait: 2000 }],
    },
    {
      name: 'nearby',
      about: 'A friend nearby, from New game (nobody close by in the test)',
      steps: [{ click: NEARBY }, { wait: SETTLE }],
    },
  ],
];

/** Every shot, in route order (compare.mjs looks shots up here). */
export const SHOTS = ROUTES.flat();
