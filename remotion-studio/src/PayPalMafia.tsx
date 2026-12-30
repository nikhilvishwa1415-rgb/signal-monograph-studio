import React from 'react';
import {
  AbsoluteFill,
  Audio,
  Img,
  OffthreadVideo,
  Sequence,
  interpolate,
  spring,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from 'remotion';
import './fonts.css';
import {
  AMBER,
  AMBER_DEEP,
  BlackIntertitle,
  CREAM,
  CREAM_SOFT,
  FilmGrain,
  FONT_MONO,
  FONT_SANS,
  FONT_SERIF,
  FontLoader,
  GlowingHero,
  GoboCreamBg,
  INK,
  MUTED_DARK,
  MarkerSwipe,
  OrangeDiscPortrait,
  SpacedWords,
  VOID,
  Vignette,
  WhiteCursorCard,
  YELLOW_MARKER,
} from './components';

const p = (name: string) => staticFile(`photos/${name}`);
const v = (name: string) => staticFile(`videos/${name}`);

// Full-bleed moody cinema photo with smooth continuous Ken Burns drift (ZERO static frames!)
const CinemaPlate: React.FC<{
  src: string;
  fromScale?: number;
  toScale?: number;
  fromX?: number;
  toX?: number;
  dur: number;
  filter?: string;
  tint?: string;
  objectPosition?: string;
  children?: React.ReactNode;
}> = ({
  src,
  fromScale = 1.02,
  toScale = 1.09,
  fromX = 0,
  toX = 0,
  dur,
  filter = 'contrast(1.08) brightness(0.76) saturate(0.72)',
  tint = 'rgba(6, 18, 22, 0.22)',
  objectPosition = '50% 42%',
  children,
}) => {
  const frame = useCurrentFrame();
  const scale = interpolate(frame, [0, dur], [fromScale, toScale], { extrapolateRight: 'clamp' });
  const tx = interpolate(frame, [0, dur], [fromX, toX], { extrapolateRight: 'clamp' });
  return (
    <AbsoluteFill style={{ backgroundColor: VOID, overflow: 'hidden' }}>
      <Img
        src={src}
        style={{
          width: '100%',
          height: '100%',
          objectFit: 'cover',
          objectPosition,
          transform: `scale(${scale}) translateX(${tx}px)`,
          filter,
        }}
      />
      <AbsoluteFill style={{ backgroundColor: tint, pointerEvents: 'none' }} />
      <Vignette strength={0.52} />
      {children}
    </AbsoluteFill>
  );
};

// S01d — Rapid 0.32s archival founder strobe burst (metromedia / dopemotionzone)
const FounderStrobe: React.FC = () => {
  const frame = useCurrentFrame();
  const list = [
    { file: 'portrait_peter_thiel.jpg', name: 'Peter Thiel', pos: '50% 22%' },
    { file: 'portrait_elon_musk.jpg', name: 'Elon Musk', pos: '50% 20%' },
    { file: 'portrait_max_levchin.jpg', name: 'Max Levchin', pos: '50% 22%' },
    { file: 'portrait_reid_hoffman.jpg', name: 'Reid Hoffman', pos: '50% 20%' },
    { file: 'portrait_chad_hurley.jpg', name: 'Chad Hurley', pos: '50% 20%' },
    { file: 'portrait_steve_chen.jpg', name: 'Steve Chen', pos: '50% 18%' },
    { file: 'portrait_jawed_karim.jpg', name: 'Jawed Karim', pos: '50% 22%' },
    { file: 'portrait_david_sacks.jpg', name: 'David Sacks', pos: '50% 45%' },
  ];
  const step = 9; // ~0.30s per flash
  const idx = Math.min(list.length - 1, Math.floor(frame / step));
  const local = frame % step;
  const punch = interpolate(local, [0, step], [1.08, 1.01]);
  const item = list[idx];
  const flash = local === 0 ? 0.32 : 0;

  return (
    <AbsoluteFill style={{ backgroundColor: VOID, justifyContent: 'center', alignItems: 'center' }}>
      <Img
        src={p(item.file)}
        style={{
          position: 'absolute',
          width: '100%',
          height: '100%',
          objectFit: 'cover',
          objectPosition: item.pos,
          filter: 'grayscale(100%) contrast(1.25) brightness(0.62) blur(14px)',
          transform: `scale(1.16)`,
        }}
      />
      <div
        style={{
          width: 480,
          height: 540,
          overflow: 'hidden',
          borderRadius: 6,
          transform: `scale(${punch})`,
          boxShadow: '0 28px 80px rgba(0,0,0,0.72)',
          border: '2px solid rgba(255,255,255,0.14)',
        }}
      >
        <Img
          src={p(item.file)}
          style={{
            width: '100%',
            height: '100%',
            objectFit: 'cover',
            objectPosition: item.pos,
            filter: 'grayscale(100%) contrast(1.15)',
          }}
        />
      </div>
      <div
        style={{
          position: 'absolute',
          bottom: 108,
          fontFamily: FONT_SANS,
          fontSize: 32,
          fontWeight: 500,
          letterSpacing: '-0.02em',
          color: '#F4F3F0',
          textShadow: '0 2px 18px rgba(0,0,0,0.85)',
        }}
      >
        {item.name}
      </div>
      {flash > 0 && <AbsoluteFill style={{ backgroundColor: '#FFFFFF', opacity: flash }} />}
      <Vignette strength={0.55} />
    </AbsoluteFill>
  );
};

// S01e & S06b — Tight overlapped real founder cutout mashup (saasflash / metromedia)
const FounderMashup: React.FC<{
  words: Array<{ text: string; accent?: boolean; weight?: number }>;
  dur: number;
  bgSrc: string;
}> = ({ words, dur, bgSrc }) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const drift = interpolate(frame, [0, dur], [1.0, 1.07]);
  const heads = [
    { file: 'portrait_reid_hoffman.jpg', x: -460, y: 36, s: 290, pos: '50% 18%', d: 4 },
    { file: 'portrait_max_levchin.jpg', x: -245, y: 12, s: 320, pos: '50% 22%', d: 2 },
    { file: 'portrait_peter_thiel.jpg', x: 0, y: -14, s: 370, pos: '50% 20%', d: 0 },
    { file: 'portrait_elon_musk.jpg', x: 255, y: 16, s: 320, pos: '50% 20%', d: 2 },
    { file: 'portrait_david_sacks.jpg', x: 465, y: 40, s: 280, pos: '50% 45%', d: 5 },
  ];

  return (
    <AbsoluteFill style={{ backgroundColor: VOID, overflow: 'hidden' }}>
      <Img
        src={bgSrc}
        style={{
          width: '100%',
          height: '100%',
          objectFit: 'cover',
          filter: 'grayscale(70%) brightness(0.28) blur(10px)',
          transform: `scale(${drift * 1.08})`,
        }}
      />
      <div
        style={{
          position: 'absolute',
          inset: 0,
          display: 'flex',
          justifyContent: 'center',
          alignItems: 'center',
          transform: `scale(${drift}) translateY(-34px)`,
        }}
      >
        {heads.map((h, i) => {
          const sp = spring({
            frame: Math.max(0, frame - h.d),
            fps,
            config: { damping: 16, stiffness: 180, mass: 0.75 },
          });
          const ty = interpolate(sp, [0, 1], [60, 0]);
          const op = interpolate(frame - h.d, [0, 6], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' });
          return (
            <div
              key={i}
              style={{
                position: 'absolute',
                width: h.s,
                height: h.s * 1.12,
                transform: `translate(${h.x}px, ${h.y + ty}px)`,
                opacity: op,
                borderRadius: 10,
                overflow: 'hidden',
                border: '3px solid rgba(255,255,255,0.12)',
                boxShadow: '0 24px 64px rgba(0,0,0,0.68)',
                zIndex: 10 - Math.abs(i - 2),
              }}
            >
              <Img
                src={p(h.file)}
                style={{
                  width: '100%',
                  height: '100%',
                  objectFit: 'cover',
                  objectPosition: h.pos,
                  filter: 'grayscale(100%) contrast(1.14) brightness(0.95)',
                }}
              />
            </div>
          );
        })}
      </div>
      <AbsoluteFill
        style={{
          background: 'linear-gradient(to top, rgba(4,4,6,0.92) 0%, rgba(4,4,6,0.1) 45%, rgba(4,4,6,0.35) 100%)',
        }}
      />
      <SpacedWords words={words} startFrame={4} stagger={5} y="82%" size={50} gap={34} glow />
    </AbsoluteFill>
  );
};

// S03 — Confinity 1998 on pure warm cream with gobo light + solid #DF702A orange discs (saasflash)
const ConfinityScene: React.FC = () => {
  const frame = useCurrentFrame();
  const yearOpacity = interpolate(frame, [0, 18, 60], [0, 0.14, 0.08], { extrapolateRight: 'clamp' });
  const titleX = interpolate(frame, [0, 200], [0, -18]);
  const camScale = interpolate(frame, [0, 160], [0.98, 1.03], { extrapolateRight: 'clamp' });

  return (
    <AbsoluteFill>
      <GoboCreamBg warm />
      <AbsoluteFill
        style={{
          justifyContent: 'center',
          alignItems: 'center',
          transform: `scale(${camScale})`,
        }}
      >
        <div
          style={{
            position: 'absolute',
            fontFamily: FONT_SANS,
            fontSize: 390,
            fontWeight: 800,
            letterSpacing: '-0.06em',
            color: INK,
            opacity: yearOpacity,
            transform: `translate(${titleX}px, -40px)`,
            userSelect: 'none',
          }}
        >
          1998
        </div>

        <div
          style={{
            position: 'absolute',
            top: 120,
            fontFamily: FONT_SANS,
            fontSize: 56,
            fontWeight: 600,
            letterSpacing: '-0.03em',
            color: INK,
          }}
        >
          Started as <span style={{ color: AMBER_DEEP }}>Confinity</span>
        </div>

        <div style={{ display: 'flex', gap: 150, marginTop: 90 }}>
          <OrangeDiscPortrait
            src={p('portrait_peter_thiel.jpg')}
            name="Peter Thiel"
            sub="Co-founder"
            discSize={285}
            objectPosition="50% 22%"
            startFrame={78}
          />
          <OrangeDiscPortrait
            src={p('portrait_max_levchin.jpg')}
            name="Max Levchin"
            sub="Co-founder"
            discSize={285}
            objectPosition="50% 22%"
            startFrame={100}
          />
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// S04 — saasflash "Elon tried to merge [circle] into [circle]" on pure warm cream!
const XcomMergeScene: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const isMerged = frame >= 184; // March 2000 (f656 - f472 = 184)
  const mergeSpring = spring({
    frame: Math.max(0, frame - 184),
    fps,
    config: { damping: 14, stiffness: 150, mass: 0.9 },
  });
  const leftX = interpolate(mergeSpring, [0, 1], [-280, 0]);
  const rightX = interpolate(mergeSpring, [0, 1], [280, 0]);
  const badgeOpacity = interpolate(frame, [10, 26], [0, 1], { extrapolateRight: 'clamp' });
  const mergedPop = spring({
    frame: Math.max(0, frame - 208),
    fps,
    config: { damping: 13, stiffness: 190 },
  });
  const muskIn = spring({
    frame: Math.max(0, frame - 42),
    fps,
    config: { damping: 16, stiffness: 200 },
  });
  const camScale = interpolate(frame, [0, 245], [0.985, 1.035]);
  const lineDash = (frame * 1.4) % 24;

  return (
    <AbsoluteFill>
      <GoboCreamBg warm />
      <AbsoluteFill
        style={{
          justifyContent: 'center',
          alignItems: 'center',
          transform: `scale(${camScale})`,
        }}
      >
        {/* Clean staggered saasflash headline */}
        <div
          style={{
            position: 'absolute',
            top: 112,
            textAlign: 'center',
            fontFamily: FONT_SANS,
            fontSize: 54,
            fontWeight: 600,
            letterSpacing: '-0.03em',
            color: INK,
            lineHeight: 1.08,
          }}
        >
          {frame < 184 ? (
            <>
              <div>1999 · Elon Musk built</div>
              <div style={{ color: AMBER_DEEP }}>X.com</div>
            </>
          ) : (
            <>
              <div>March 2000</div>
              <div style={{ color: AMBER_DEEP }}>they merged</div>
            </>
          )}
        </div>

        {/* Dashed connector */}
        <svg
          width="900"
          height="240"
          style={{ position: 'absolute', top: 440, pointerEvents: 'none', opacity: isMerged ? 0 : 0.7 }}
        >
          <line
            x1="210"
            y1="120"
            x2="690"
            y2="120"
            stroke={AMBER}
            strokeWidth={3}
            strokeDasharray="10 10"
            strokeDashoffset={-lineDash}
          />
        </svg>

        {/* Left Circle: Confinity */}
        <div
          style={{
            position: 'absolute',
            transform: `translate(${leftX}px, 34px) scale(${isMerged ? interpolate(mergeSpring, [0, 1], [1, 0.2]) : 1})`,
            opacity: badgeOpacity * (isMerged ? interpolate(mergeSpring, [0, 0.9], [1, 0]) : 1),
            width: 240,
            height: 240,
            borderRadius: '50%',
            backgroundColor: '#FFFFFF',
            boxShadow: '0 22px 54px rgba(27,26,29,0.16)',
            display: 'flex',
            flexDirection: 'column',
            justifyContent: 'center',
            alignItems: 'center',
            fontFamily: FONT_SANS,
          }}
        >
          <div style={{ fontSize: 34, fontWeight: 700, color: INK, letterSpacing: '-0.03em' }}>Confinity</div>
          <div style={{ fontSize: 18, color: '#6E685F', marginTop: 4 }}>1998</div>
        </div>

        {/* Right Circle: X.com + Elon Musk */}
        <div
          style={{
            position: 'absolute',
            transform: `translate(${rightX}px, 34px) scale(${isMerged ? interpolate(mergeSpring, [0, 1], [1, 0.2]) : 1})`,
            opacity: badgeOpacity * (isMerged ? interpolate(mergeSpring, [0, 0.9], [1, 0]) : 1),
            display: 'flex',
            flexDirection: 'column',
            alignItems: 'center',
          }}
        >
          <div
            style={{
              width: 240,
              height: 240,
              borderRadius: '50%',
              backgroundColor: INK,
              boxShadow: '0 22px 54px rgba(27,26,29,0.24)',
              display: 'flex',
              flexDirection: 'column',
              justifyContent: 'center',
              alignItems: 'center',
              fontFamily: FONT_SANS,
            }}
          >
            <div style={{ fontSize: 44, fontWeight: 700, color: '#F5F3EE', letterSpacing: '-0.03em' }}>X.com</div>
            <div style={{ fontSize: 18, color: MUTED_DARK, marginTop: 4 }}>1999</div>
          </div>
        </div>

        {/* Elon portrait floating clean above X.com */}
        {!isMerged && (
          <div
            style={{
              position: 'absolute',
              transform: `translate(280px, ${interpolate(muskIn, [0, 1], [-220, -185])}px) scale(${interpolate(muskIn, [0, 1], [0.75, 1])})`,
              opacity: muskIn,
              width: 144,
              height: 144,
              borderRadius: '50%',
              overflow: 'hidden',
              border: `5px solid ${AMBER}`,
              boxShadow: '0 14px 36px rgba(0,0,0,0.2)',
            }}
          >
            <Img
              src={p('portrait_elon_musk.jpg')}
              style={{
                width: '100%',
                height: '100%',
                objectFit: 'cover',
                objectPosition: '50% 20%',
                filter: 'grayscale(100%) contrast(1.12)',
              }}
            />
          </div>
        )}

        {/* Merged PayPal solid orange disc */}
        {frame >= 200 && (
          <div
            style={{
              position: 'absolute',
              transform: `translateY(34px) scale(${interpolate(mergedPop, [0, 1], [0.4, 1.0])})`,
              width: 310,
              height: 310,
              borderRadius: '50%',
              backgroundColor: AMBER,
              boxShadow: '0 26px 68px rgba(223,112,42,0.34)',
              display: 'flex',
              flexDirection: 'column',
              justifyContent: 'center',
              alignItems: 'center',
              fontFamily: FONT_SANS,
            }}
          >
            <div style={{ fontSize: 56, fontWeight: 800, color: INK, letterSpacing: '-0.04em' }}>PayPal</div>
            <div style={{ fontSize: 20, fontWeight: 600, color: '#2B1F16', marginTop: 4 }}>March 2000</div>
          </div>
        )}
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// S05b — saasflash Frame 7 tilted macro article excerpt + orange marker wipe!
const ArticleHighlightScene: React.FC<{
  pub: string;
  headlineTop: string;
  highlightLine: string;
  headlineBottom: string;
  date: string;
  markerColor?: string;
  darkBackdrop?: boolean;
  bgPhoto?: string;
}> = ({
  pub,
  headlineTop,
  highlightLine,
  headlineBottom,
  date,
  markerColor = AMBER,
  darkBackdrop = false,
  bgPhoto,
}) => {
  const frame = useCurrentFrame();
  const scale = interpolate(frame, [0, 140], [1.0, 1.075], { extrapolateRight: 'clamp' });
  const rot = interpolate(frame, [0, 140], [-2.2, -0.8], { extrapolateRight: 'clamp' });
  const focusBlur = interpolate(frame, [0, 14], [9, 0], { extrapolateRight: 'clamp' });
  const swipe = interpolate(frame, [18, 48], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' });

  return (
    <AbsoluteFill
      style={{
        backgroundColor: darkBackdrop ? '#0D0E11' : '#DFDAD0',
        justifyContent: 'center',
        alignItems: 'center',
        overflow: 'hidden',
      }}
    >
      {/* Background blurred press fragments for depth */}
      {bgPhoto && (
        <Img
          src={bgPhoto}
          style={{
            position: 'absolute',
            width: '100%',
            height: '100%',
            objectFit: 'cover',
            filter: `grayscale(100%) blur(12px) brightness(${darkBackdrop ? 0.25 : 0.72})`,
            transform: `scale(${scale * 1.08})`,
          }}
        />
      )}
      {!darkBackdrop && (
        <div
          style={{
            position: 'absolute',
            width: 820,
            height: 440,
            background: '#F4F1EA',
            transform: 'translate(-440px, -190px) rotate(-6deg)',
            boxShadow: '0 20px 50px rgba(0,0,0,0.09)',
            filter: 'blur(3px)',
            opacity: 0.72,
          }}
        />
      )}
      {!darkBackdrop && (
        <div
          style={{
            position: 'absolute',
            width: 720,
            height: 360,
            background: '#F4F1EA',
            transform: 'translate(460px, 210px) rotate(4deg)',
            boxShadow: '0 20px 50px rgba(0,0,0,0.09)',
            filter: 'blur(3px)',
            opacity: 0.68,
          }}
        />
      )}

      {/* Main tilted macro paper excerpt */}
      <div
        style={{
          position: 'relative',
          width: 1220,
          backgroundColor: '#FAF7F0',
          padding: '74px 92px 80px',
          borderRadius: 6,
          boxShadow: '0 38px 110px rgba(0,0,0,0.28)',
          transform: `scale(${scale}) rotate(${rot}deg)`,
          filter: focusBlur > 0.2 ? `blur(${focusBlur}px)` : 'none',
          fontFamily: FONT_SANS,
          color: INK,
        }}
      >
        <div
          style={{
            fontFamily: FONT_MONO,
            fontSize: 18,
            fontWeight: 600,
            letterSpacing: '0.12em',
            textTransform: 'uppercase',
            color: '#635D54',
            marginBottom: 24,
            display: 'flex',
            justifyContent: 'space-between',
          }}
        >
          <span>{pub}</span>
          <span>{date}</span>
        </div>

        <div
          style={{
            fontSize: 66,
            fontWeight: 700,
            letterSpacing: '-0.035em',
            lineHeight: 1.16,
          }}
        >
          <div>{headlineTop}</div>
          <div style={{ position: 'relative', display: 'inline-block', zIndex: 1 }}>
            <MarkerSwipe progress={swipe} color={markerColor} height={78} top={0} />
            <span style={{ color: INK }}>{highlightLine}</span>
          </div>
          <div style={{ marginTop: 6 }}>{headlineBottom}</div>
        </div>
      </div>
      <Vignette strength={darkBackdrop ? 0.5 : 0.2} />
    </AbsoluteFill>
  );
};

// S07 — EXACT saasflash 16:9 Frame 5 ("Founder lesson" ultra-minimal warm cream canvas!)
const ThreeWeaponsScene: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const camScale = interpolate(frame, [0, 220], [0.985, 1.03]);
  const items = [
    { label: 'Exit capital', x: -450, y: 80, sq: 22, delay: 42 },
    { label: 'Fraud defense', x: -10, y: 175, sq: 32, delay: 84 },
    { label: 'Build monopolies', x: 430, y: 65, sq: 26, delay: 132 },
  ];

  return (
    <AbsoluteFill>
      <GoboCreamBg warm />
      <AbsoluteFill
        style={{
          justifyContent: 'center',
          alignItems: 'center',
          transform: `scale(${camScale})`,
          fontFamily: FONT_SANS,
        }}
      >
        <div
          style={{
            position: 'absolute',
            top: 158,
            fontSize: 88,
            fontWeight: 600,
            letterSpacing: '-0.04em',
            color: INK,
          }}
        >
          Three weapons
        </div>

        {items.map((it, i) => {
          const sp = spring({
            frame: Math.max(0, frame - it.delay),
            fps,
            config: { damping: 16, stiffness: 200 },
          });
          const op = interpolate(frame - it.delay, [0, 8], [0, 1], {
            extrapolateLeft: 'clamp',
            extrapolateRight: 'clamp',
          });
          const ty = interpolate(sp, [0, 1], [24, 0]);
          return (
            <div
              key={i}
              style={{
                position: 'absolute',
                transform: `translate(${it.x}px, ${it.y + ty}px)`,
                opacity: op,
                display: 'flex',
                flexDirection: 'column',
                alignItems: 'center',
                gap: 20,
              }}
            >
              <div
                style={{
                  width: it.sq,
                  height: it.sq,
                  backgroundColor: AMBER,
                  borderRadius: 2,
                }}
              />
              <div
                style={{
                  fontSize: 40,
                  fontWeight: 500,
                  letterSpacing: '-0.025em',
                  color: '#34312D',
                }}
              >
                {it.label}
              </div>
            </div>
          );
        })}

        {/* Quiet tagline fading in at end */}
        {frame >= 165 && (
          <div
            style={{
              position: 'absolute',
              bottom: 132,
              fontSize: 32,
              fontWeight: 400,
              color: '#5B554D',
              opacity: interpolate(frame, [165, 180], [0, 1], { extrapolateRight: 'clamp' }),
            }}
          >
            never compete — <span style={{ color: AMBER_DEEP, fontWeight: 600 }}>own the category.</span>
          </div>
        )}
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// S11a — Crisp 3-column full-bleed YouTube founders split (metromedia / itswylvo)
const YouTubeTriptych: React.FC = () => {
  const frame = useCurrentFrame();
  const cols = [
    { file: 'portrait_chad_hurley.jpg', name: 'Chad Hurley', pos: '50% 18%', trigger: 40 },
    { file: 'portrait_steve_chen.jpg', name: 'Steve Chen', pos: '50% 16%', trigger: 68 },
    { file: 'portrait_jawed_karim.jpg', name: 'Jawed Karim', pos: '50% 20%', trigger: 96 },
  ];
  const scale = interpolate(frame, [0, 140], [1.0, 1.06]);

  return (
    <AbsoluteFill style={{ backgroundColor: VOID, flexDirection: 'row' }}>
      {cols.map((c, i) => {
        const active = frame >= c.trigger;
        const brighten = active ? interpolate(frame - c.trigger, [0, 8], [0.22, 0.88], { extrapolateRight: 'clamp' }) : 0.22;
        return (
          <div
            key={i}
            style={{
              flex: 1,
              position: 'relative',
              overflow: 'hidden',
              borderRight: i < 2 ? '3px solid #040406' : 'none',
            }}
          >
            <Img
              src={p(c.file)}
              style={{
                width: '100%',
                height: '100%',
                objectFit: 'cover',
                objectPosition: c.pos,
                transform: `scale(${scale + i * 0.015})`,
                filter: `grayscale(100%) contrast(1.15) brightness(${brighten})`,
              }}
            />
            <div
              style={{
                position: 'absolute',
                bottom: 92,
                left: 0,
                right: 0,
                textAlign: 'center',
                fontFamily: FONT_SANS,
                fontSize: 30,
                fontWeight: 500,
                color: active ? '#F5F4F1' : 'rgba(245,244,241,0.35)',
                textShadow: '0 2px 16px rgba(0,0,0,0.85)',
              }}
            >
              {c.name}
            </div>
          </div>
        );
      })}
      <GlowingHero text="YouTube" sub="2005" size={118} startFrame={112} y="62%" />
    </AbsoluteFill>
  );
};

// S11b — saasflash OpenAI Frame 6 minimal orange bar comparison ($1.5B vs $1.65B)
const YouTubeBarScene: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const b1 = spring({ frame: Math.max(0, frame - 8), fps, config: { damping: 18, stiffness: 160 } });
  const b2 = spring({ frame: Math.max(0, frame - 36), fps, config: { damping: 16, stiffness: 140 } });
  const h1 = interpolate(b1, [0, 1], [0, 410]);
  const h2 = interpolate(b2, [0, 1], [0, 452]);
  const camScale = interpolate(frame, [0, 165], [0.985, 1.03]);

  return (
    <AbsoluteFill>
      <GoboCreamBg warm />
      <AbsoluteFill
        style={{
          justifyContent: 'center',
          alignItems: 'center',
          transform: `scale(${camScale})`,
          fontFamily: FONT_SANS,
        }}
      >
        <div
          style={{
            position: 'absolute',
            top: 108,
            fontSize: 52,
            fontWeight: 600,
            letterSpacing: '-0.03em',
            color: INK,
          }}
        >
          Google bought YouTube for <span style={{ color: AMBER_DEEP }}>+10% more</span>
        </div>

        <div
          style={{
            display: 'flex',
            alignItems: 'flex-end',
            gap: 160,
            height: 520,
            marginTop: 120,
            borderBottom: `2px solid rgba(27,26,29,0.22)`,
            paddingBottom: 2,
          }}
        >
          <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 18 }}>
            <div
              style={{
                fontSize: 42,
                fontWeight: 700,
                color: INK,
                fontVariantNumeric: 'tabular-nums',
                opacity: interpolate(frame, [14, 24], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' }),
              }}
            >
              $1.50B
            </div>
            <div
              style={{
                width: 210,
                height: h1,
                backgroundColor: INK,
                borderRadius: '10px 10px 0 0',
                boxShadow: '0 14px 40px rgba(0,0,0,0.14)',
              }}
            />
          </div>

          <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 18 }}>
            <div
              style={{
                fontSize: 46,
                fontWeight: 800,
                color: AMBER_DEEP,
                fontVariantNumeric: 'tabular-nums',
                opacity: interpolate(frame, [44, 56], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' }),
              }}
            >
              $1.65B
            </div>
            <div
              style={{
                width: 210,
                height: h2,
                backgroundColor: AMBER,
                borderRadius: '10px 10px 0 0',
                boxShadow: '0 18px 48px rgba(223,112,42,0.28)',
              }}
            />
          </div>
        </div>

        <div style={{ display: 'flex', gap: 160, marginTop: 22 }}>
          <div style={{ width: 210, textAlign: 'center', fontSize: 28, fontWeight: 600, color: '#4E4A44' }}>
            PayPal · 2002
          </div>
          <div style={{ width: 210, textAlign: 'center', fontSize: 28, fontWeight: 600, color: INK }}>
            YouTube · 2006
          </div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// S12b — saasflash Frame 10 minimal pie wedge (10%+ Facebook stake)
const PieStakeScene: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const sweep = spring({ frame: Math.max(0, frame - 6), fps, config: { damping: 16, stiffness: 120 } });
  const angle = interpolate(sweep, [0, 1], [0, 38]); // ~10.2% wedge!
  const r = 190;
  const rad = (angle - 90) * (Math.PI / 180);
  const x = 220 + r * Math.cos(rad);
  const y = 220 + r * Math.sin(rad);
  const wedgePath = `M 220 220 L 220 ${220 - r} A ${r} ${r} 0 0 1 ${x} ${y} Z`;
  const camScale = interpolate(frame, [0, 80], [0.97, 1.04]);

  return (
    <AbsoluteFill>
      <GoboCreamBg warm />
      <AbsoluteFill
        style={{
          justifyContent: 'center',
          alignItems: 'center',
          transform: `scale(${camScale})`,
          fontFamily: FONT_SANS,
        }}
      >
        <div style={{ fontSize: 48, fontWeight: 600, color: INK, letterSpacing: '-0.03em', marginBottom: 42 }}>
          Facebook’s first outside check · <span style={{ color: AMBER_DEEP }}>$500K</span>
        </div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 90 }}>
          <svg width="440" height="440" viewBox="0 0 440 440">
            <circle cx="220" cy="220" r={r} fill={INK} />
            <path d={wedgePath} fill={AMBER} />
          </svg>
          <div>
            <div style={{ fontSize: 108, fontWeight: 800, color: AMBER_DEEP, letterSpacing: '-0.05em' }}>10%+</div>
            <div style={{ fontSize: 28, color: '#5A554E', marginTop: 6 }}>for half a million dollars</div>
          </div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// S14 — EXACT saasflash OpenAI Frame 8 ("That's the real problem" founder tree on pure cream!)
const NextGenTreeScene: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const nodes = [
    { file: 'portrait_max_levchin.jpg', name: 'Max Levchin', role: 'Affirm · 2012', x: -390, delay: 8, pos: '50% 22%' },
    { file: 'portrait_roelof_botha.jpg', name: 'Roelof Botha', role: 'Sequoia Capital', x: 0, delay: 84, pos: '50% 20%' },
    { file: 'portrait_keith_rabois.jpg', name: 'Keith Rabois', role: 'Founders Fund', x: 390, delay: 132, pos: '50% 22%' },
  ];
  const camScale = interpolate(frame, [0, 220], [0.985, 1.035]);
  const dash = (frame * 1.4) % 24;

  return (
    <AbsoluteFill>
      <GoboCreamBg warm />
      <AbsoluteFill
        style={{
          justifyContent: 'center',
          alignItems: 'center',
          transform: `scale(${camScale})`,
          fontFamily: FONT_SANS,
        }}
      >
        <div
          style={{
            position: 'absolute',
            top: 96,
            textAlign: 'center',
            fontSize: 58,
            fontWeight: 600,
            letterSpacing: '-0.03em',
            color: INK,
            lineHeight: 1.08,
          }}
        >
          <span>Funding the </span>
          <span style={{ color: AMBER_DEEP }}>next generation</span>
        </div>

        {/* Clean dashed orthogonal curves into 1 central PayPal hub */}
        <svg width="1100" height="210" style={{ position: 'absolute', top: 650, pointerEvents: 'none' }}>
          <path
            d="M 160 0 C 160 120, 550 75, 550 185"
            fill="none"
            stroke="#8B847A"
            strokeWidth={2.5}
            strokeDasharray="8 8"
            strokeDashoffset={-dash}
          />
          <path
            d="M 550 0 L 550 185"
            fill="none"
            stroke={AMBER}
            strokeWidth={3}
            strokeDasharray="8 8"
            strokeDashoffset={-dash}
          />
          <path
            d="M 940 0 C 940 120, 550 75, 550 185"
            fill="none"
            stroke="#8B847A"
            strokeWidth={2.5}
            strokeDasharray="8 8"
            strokeDashoffset={-dash}
          />
        </svg>

        {/* 3 crisp rounded-square portraits */}
        {nodes.map((n, i) => {
          const sp = spring({
            frame: Math.max(0, frame - n.delay),
            fps,
            config: { damping: 16, stiffness: 190 },
          });
          const op = interpolate(frame - n.delay, [0, 8], [0, 1], { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' });
          const ty = interpolate(sp, [0, 1], [32, 0]);
          return (
            <div
              key={i}
              style={{
                position: 'absolute',
                transform: `translate(${n.x}px, ${-72 + ty}px)`,
                opacity: op,
                display: 'flex',
                flexDirection: 'column',
                alignItems: 'center',
              }}
            >
              <div
                style={{
                  width: 220,
                  height: 220,
                  borderRadius: 18,
                  overflow: 'hidden',
                  boxShadow: '0 22px 50px rgba(27,26,29,0.16)',
                  border: '4px solid #FFFFFF',
                }}
              >
                <Img
                  src={p(n.file)}
                  style={{
                    width: '100%',
                    height: '100%',
                    objectFit: 'cover',
                    objectPosition: n.pos,
                    filter: 'grayscale(100%) contrast(1.12)',
                  }}
                />
              </div>
              <div style={{ marginTop: 18, fontSize: 28, fontWeight: 600, color: INK }}>{n.name}</div>
              <div style={{ marginTop: 4, fontSize: 20, color: '#5A554E' }}>{n.role}</div>
            </div>
          );
        })}

        {/* Single crisp PayPal hub circle */}
        <div
          style={{
            position: 'absolute',
            bottom: 122,
            width: 146,
            height: 146,
            borderRadius: '50%',
            backgroundColor: '#FFFFFF',
            boxShadow: '0 20px 54px rgba(27,26,29,0.18)',
            display: 'flex',
            justifyContent: 'center',
            alignItems: 'center',
            border: `4px solid ${AMBER}`,
            fontSize: 30,
            fontWeight: 800,
            color: INK,
            letterSpacing: '-0.03em',
          }}
        >
          PayPal
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// S15 — Rapid dopemotionzone 6-noun montage locked to exact syllables!
const SixNounMontage: React.FC = () => {
  const frame = useCurrentFrame(); // 0..173 (93.40 -> 99.17s)
  const shots = [
    { start: 0, end: 52, word: 'one app.', type: 'img', src: p('cinema_crt_pedestal.jpg'), pos: '50% 45%' },
    { start: 52, end: 76, word: 'rockets', type: 'vid', src: v('vid_spacex_demo2_rollout_obsidian.mp4'), pos: '50% 50%' },
    { start: 76, end: 97, word: 'cars', type: 'img', src: p('company_tesla_assembly_line.jpg'), pos: '50% 45%' },
    { start: 97, end: 117, word: 'video', type: 'img', src: p('portrait_chad_hurley.jpg'), pos: '50% 22%' },
    { start: 117, end: 132, word: 'work', type: 'img', src: p('portrait_reid_hoffman.jpg'), pos: '50% 22%' },
    { start: 132, end: 151, word: 'credit', type: 'img', src: p('company_nyse_trading_floor_1963.jpg'), pos: '50% 42%' },
    { start: 151, end: 174, word: 'defense', type: 'img', src: p('portrait_peter_thiel.jpg'), pos: '50% 22%' },
  ];
  const cur = shots.find((s) => frame >= s.start && frame < s.end) ?? shots[shots.length - 1];
  const local = frame - cur.start;
  const scale = interpolate(local, [0, Math.max(1, cur.end - cur.start)], [1.08, 1.0]);

  return (
    <AbsoluteFill style={{ backgroundColor: VOID, overflow: 'hidden' }}>
      {cur.type === 'vid' ? (
        <OffthreadVideo
          src={cur.src}
          muted
          style={{
            width: '100%',
            height: '100%',
            objectFit: 'cover',
            filter: 'contrast(1.15) brightness(0.76) saturate(0.6)',
            transform: `scale(${scale})`,
          }}
        />
      ) : (
        <Img
          src={cur.src}
          style={{
            width: '100%',
            height: '100%',
            objectFit: 'cover',
            objectPosition: cur.pos,
            filter: 'grayscale(80%) contrast(1.16) brightness(0.64)',
            transform: `scale(${scale})`,
          }}
        />
      )}
      <Vignette strength={0.58} />
      <GlowingHero text={cur.word} size={cur.word === 'one app.' ? 96 : 128} startFrame={cur.start} y="50%" />
      {local === 0 && <AbsoluteFill style={{ backgroundColor: '#FFFFFF', opacity: 0.24 }} />}
    </AbsoluteFill>
  );
};

// S16c — Clean minimal saasflash 4-point orange sparkle closer
const SparkleCloser: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const sp = spring({ frame, fps, config: { damping: 14, stiffness: 180 } });
  const rot = interpolate(sp, [0, 1], [-45, 0]);
  const scale = interpolate(sp, [0, 1], [0.5, 1]);
  const txtOp = interpolate(frame, [8, 18], [0, 1], { extrapolateRight: 'clamp' });

  return (
    <AbsoluteFill
      style={{
        backgroundColor: CREAM_SOFT,
        justifyContent: 'center',
        alignItems: 'center',
        flexDirection: 'column',
        gap: 28,
      }}
    >
      <svg
        width="88"
        height="88"
        viewBox="0 0 100 100"
        style={{ transform: `rotate(${rot}deg) scale(${scale})` }}
      >
        <path
          d="M50 0 C54 34, 66 46, 100 50 C66 54, 54 66, 50 100 C46 66, 34 54, 0 50 C34 46, 46 34, 50 0 Z"
          fill={AMBER}
        />
      </svg>
      <div
        style={{
          fontFamily: FONT_SANS,
          fontSize: 36,
          fontWeight: 600,
          letterSpacing: '-0.03em',
          color: INK,
          opacity: txtOp,
        }}
      >
        signal monograph
      </div>
    </AbsoluteFill>
  );
};

export const PayPalMafia: React.FC = () => {
  return (
    <FontLoader>
      <AbsoluteFill style={{ backgroundColor: VOID }}>
        <Audio src={staticFile('audio/master_48k.wav')} />

        {/* S01a — Full-bleed moody war room (saasflash 16:9 Frame 1) */}
        <Sequence from={0} durationInFrames={41}>
          <CinemaPlate src={p('cinema_silicon_table.jpg')} dur={41} fromScale={1.0} toScale={1.06}>
            <SpacedWords words={[{ text: 'in' }, { text: '2002', weight: 600 }]} stagger={5} y="54%" size={52} />
          </CinemaPlate>
        </Sequence>

        {/* S01b — eBay HQ full-bleed (dopemotionzone) */}
        <Sequence from={41} durationInFrames={37}>
          <CinemaPlate
            src={p('company_ebay_hq.jpg')}
            dur={37}
            fromScale={1.04}
            toScale={1.12}
            filter="grayscale(75%) contrast(1.14) brightness(0.62)"
          >
            <SpacedWords
              words={[{ text: 'eBay' }, { text: 'bought' }, { text: 'PayPal', weight: 600 }]}
              stagger={4}
              y="52%"
              size={50}
            />
          </CinemaPlate>
        </Sequence>

        {/* S01c — Glowing $1.5B over NYSE floor */}
        <Sequence from={78} durationInFrames={40}>
          <CinemaPlate
            src={p('company_nyse_trading_floor_1963.jpg')}
            dur={40}
            fromScale={1.03}
            toScale={1.11}
            filter="grayscale(100%) contrast(1.22) brightness(0.42)"
          >
            <GlowingHero text="$1.5B" sub="October 2002" size={162} />
          </CinemaPlate>
        </Sequence>

        {/* S01d — Rapid archival founder strobe */}
        <Sequence from={118} durationInFrames={72}>
          <FounderStrobe />
        </Sequence>

        {/* S01e — Overlapped founder mashup */}
        <Sequence from={190} durationInFrames={46}>
          <FounderMashup
            bgSrc={p('cinema_silicon_table.jpg')}
            dur={46}
            words={[
              { text: 'startup' },
              { text: 'cartel.', accent: true, weight: 700 },
            ]}
          />
        </Sequence>

        {/* Silence window #1 (7.87 -> 8.43s) */}
        <Sequence from={236} durationInFrames={17}>
          <AbsoluteFill style={{ backgroundColor: VOID }} />
        </Sequence>

        {/* S02 — Pure matte black pivot (saasflash Dune) */}
        <Sequence from={253} durationInFrames={33}>
          <BlackIntertitle text="Let me explain." size={58} />
        </Sequence>

        {/* S03a — Confinity 1998 cream + orange discs (saasflash) */}
        <Sequence from={286} durationInFrames={153}>
          <ConfinityScene />
        </Sequence>

        {/* S03b — CRT Pedestal floating PDA (saasflash 16:9 Frame 3!) */}
        <Sequence from={439} durationInFrames={33}>
          <CinemaPlate
            src={p('cinema_crt_pedestal.jpg')}
            dur={33}
            fromScale={1.0}
            toScale={1.09}
            filter="contrast(1.1) brightness(0.88) saturate(0.85)"
            tint="rgba(0,0,0,0.08)"
          >
            <SpacedWords words={[{ text: 'beamed' }, { text: 'money' }]} stagger={4} y="82%" size={44} />
          </CinemaPlate>
        </Sequence>

        {/* S04 — X.com 1999 & March 2000 merge (saasflash OpenAI Frame 3!) */}
        <Sequence from={472} durationInFrames={245}>
          <XcomMergeScene />
        </Sequence>

        {/* S05a — NYSE IPO Feb 2002 */}
        <Sequence from={717} durationInFrames={76}>
          <CinemaPlate
            src={p('company_nyse_trading_floor_1963.jpg')}
            dur={76}
            fromScale={1.02}
            toScale={1.1}
            filter="grayscale(100%) contrast(1.22) brightness(0.48)"
          >
            <GlowingHero text="IPO" sub="February 2002" size={146} />
          </CinemaPlate>
        </Sequence>

        {/* White reset flash (metromedia) */}
        <Sequence from={793} durationInFrames={32}>
          <AbsoluteFill
            style={{
              backgroundColor: '#FFFFFF',
              justifyContent: 'center',
              alignItems: 'center',
              fontFamily: FONT_SANS,
              fontSize: 48,
              fontWeight: 500,
              letterSpacing: '-0.025em',
              color: INK,
            }}
          >
            eight months later
          </AbsoluteFill>
        </Sequence>

        {/* S05b — Tilted macro press article + orange marker wipe (saasflash 16:9 Frame 7!) */}
        <Sequence from={825} durationInFrames={122}>
          <ArticleHighlightScene
            pub="Silicon Valley Dispatch"
            headlineTop="eBay agrees to acquire"
            highlightLine="PayPal for $1.5 billion"
            headlineBottom="in all-stock landmark deal"
            date="Oct 2002"
            markerColor={AMBER}
            bgPhoto={p('company_ebay_hq.jpg')}
          />
        </Sequence>

        {/* Silence window #2 */}
        <Sequence from={947} durationInFrames={17}>
          <AbsoluteFill style={{ backgroundColor: VOID }} />
        </Sequence>

        {/* S06a — Pure white spaced words + black square cursor (usvchq!) */}
        <Sequence from={964} durationInFrames={96}>
          <WhiteCursorCard words={["they", "didn't", "just", "quit"]} stagger={6} />
        </Sequence>

        {/* S06b — Tight overlapped founder mashup */}
        <Sequence from={1060} durationInFrames={79}>
          <FounderMashup
            bgSrc={p('company_paypal_hq.jpg')}
            dur={79}
            words={[
              { text: 'a' },
              { text: 'scattered' },
              { text: 'syndicate.', accent: true, weight: 700 },
            ]}
          />
        </Sequence>

        {/* S07 — Ultra-minimal warm cream 3 weapons (saasflash 16:9 Frame 5!) */}
        <Sequence from={1139} durationInFrames={221}>
          <ThreeWeaponsScene />
        </Sequence>

        {/* Silence window #3 (Climax Drop!) */}
        <Sequence from={1360} durationInFrames={20}>
          <AbsoluteFill style={{ backgroundColor: VOID }} />
        </Sequence>

        {/* S08 — Black intertitle drop */}
        <Sequence from={1380} durationInFrames={45}>
          <BlackIntertitle text="Then the mafia scattered." accentWord="scattered." size={60} />
        </Sequence>

        {/* S09a — REAL LIVE SpaceX Falcon 9 launch video (metromedia / dopemotionzone) */}
        <Sequence from={1425} durationInFrames={95}>
          <AbsoluteFill style={{ backgroundColor: VOID }}>
            <OffthreadVideo
              src={v('vid_spacex_f9_vertical_dispatch.mp4')}
              muted
              style={{
                width: '100%',
                height: '100%',
                objectFit: 'cover',
                filter: 'contrast(1.12) brightness(0.76) saturate(0.85)',
              }}
            />
            <Vignette strength={0.5} />
            <GlowingHero text="SpaceX" sub="2002 · Elon Musk" size={142} />
          </AbsoluteFill>
        </Sequence>

        {/* S09b — Tesla assembly line moody teal */}
        <Sequence from={1520} durationInFrames={65}>
          <CinemaPlate
            src={p('company_tesla_assembly_line.jpg')}
            dur={65}
            fromScale={1.02}
            toScale={1.1}
            filter="grayscale(72%) contrast(1.18) brightness(0.62)"
            tint="rgba(10,28,34,0.28)"
          >
            <GlowingHero text="Tesla" sub="electric cars" size={142} />
          </CinemaPlate>
        </Sequence>

        {/* S10 — Reid Hoffman · LinkedIn on pure warm cream (saasflash disc!) */}
        <Sequence from={1585} durationInFrames={173}>
          <AbsoluteFill>
            <GoboCreamBg warm />
            <AbsoluteFill style={{ justifyContent: 'center', alignItems: 'center', flexDirection: 'row', gap: 130 }}>
              <OrangeDiscPortrait
                src={p('portrait_reid_hoffman.jpg')}
                name="Reid Hoffman"
                sub="Co-founder"
                discSize={320}
                objectPosition="50% 20%"
                startFrame={6}
              />
              <div style={{ fontFamily: FONT_SANS }}>
                <div style={{ fontSize: 102, fontWeight: 700, letterSpacing: '-0.04em', color: INK }}>
                  LinkedIn
                </div>
                <div style={{ fontSize: 32, color: AMBER_DEEP, fontWeight: 600, marginTop: 8 }}>
                  December 2002
                </div>
                <div style={{ fontSize: 24, color: '#5B554D', marginTop: 18, maxWidth: 420, lineHeight: 1.4 }}>
                  turning online resumes into global hiring infrastructure
                </div>
              </div>
            </AbsoluteFill>
          </AbsoluteFill>
        </Sequence>

        {/* S11a — YouTube 3-column split (Hurley | Chen | Karim) */}
        <Sequence from={1758} durationInFrames={139}>
          <YouTubeTriptych />
        </Sequence>

        {/* S11b — saasflash minimal orange bar comparison ($1.5B vs $1.65B) */}
        <Sequence from={1897} durationInFrames={164}>
          <YouTubeBarScene />
        </Sequence>

        {/* S12a — Peter Thiel · Palantir moody bloom */}
        <Sequence from={2061} durationInFrames={82}>
          <CinemaPlate
            src={p('portrait_peter_thiel.jpg')}
            dur={82}
            fromScale={1.04}
            toScale={1.11}
            objectPosition="50% 22%"
            filter="grayscale(100%) contrast(1.24) brightness(0.46)"
          >
            <GlowingHero text="Palantir" sub="2003 · Peter Thiel" size={142} />
          </CinemaPlate>
        </Sequence>

        {/* S12b — earn.edits muted yellow marker press card */}
        <Sequence from={2143} durationInFrames={84}>
          <ArticleHighlightScene
            pub="Archive Filing"
            headlineTop="Peter Thiel writes"
            highlightLine="Facebook's first check"
            headlineBottom="$500,000 for 10.2% stake"
            date="Aug 2004"
            markerColor={YELLOW_MARKER}
            darkBackdrop
            bgPhoto={p('portrait_peter_thiel.jpg')}
          />
        </Sequence>

        {/* S12c — saasflash pie wedge 10%+ */}
        <Sequence from={2227} durationInFrames={80}>
          <PieStakeScene />
        </Sequence>

        {/* S13a — Yelp (metromedia white flash + Stoppelman clean uncropped portrait) */}
        <Sequence from={2307} durationInFrames={120}>
          <AbsoluteFill
            style={{
              backgroundColor: CREAM_SOFT,
              justifyContent: 'center',
              alignItems: 'center',
              flexDirection: 'row',
              gap: 120,
            }}
          >
            <div style={{ fontFamily: FONT_SANS }}>
              <div style={{ fontSize: 112, fontWeight: 700, letterSpacing: '-0.04em', color: INK }}>
                Yelp
              </div>
              <div style={{ fontSize: 30, color: AMBER_DEEP, fontWeight: 600, marginTop: 6 }}>2004</div>
              <div style={{ fontSize: 24, color: '#5A554E', marginTop: 14 }}>
                Jeremy Stoppelman &amp; Russel Simmons
              </div>
            </div>
            <OrangeDiscPortrait
              src={p('portrait_jeremy_stoppelman.jpg')}
              name="Jeremy Stoppelman"
              discSize={310}
              objectPosition="50% 22%"
              startFrame={6}
            />
          </AbsoluteFill>
        </Sequence>

        {/* S13b — David Sacks (100% UNCROPPED!) + Yammer + $1.2B glowing numeral */}
        <Sequence from={2427} durationInFrames={94}>
          <AbsoluteFill style={{ backgroundColor: VOID, overflow: 'hidden' }}>
            <Img
              src={p('portrait_david_sacks.jpg')}
              style={{
                position: 'absolute',
                width: '100%',
                height: '100%',
                objectFit: 'cover',
                filter: 'grayscale(100%) blur(24px) brightness(0.28)',
                transform: 'scale(1.18)',
              }}
            />
            <AbsoluteFill style={{ justifyContent: 'center', alignItems: 'center', flexDirection: 'row', gap: 110 }}>
              <div
                style={{
                  width: 440,
                  height: 520,
                  borderRadius: 12,
                  overflow: 'hidden',
                  backgroundColor: '#111215',
                  boxShadow: '0 26px 80px rgba(0,0,0,0.68)',
                  display: 'flex',
                  justifyContent: 'center',
                  alignItems: 'center',
                }}
              >
                <Img
                  src={p('portrait_david_sacks.jpg')}
                  style={{
                    width: '100%',
                    height: '100%',
                    objectFit: 'contain',
                    filter: 'grayscale(100%) contrast(1.12)',
                  }}
                />
              </div>
              <div style={{ fontFamily: FONT_SANS }}>
                <div style={{ fontSize: 100, fontWeight: 700, color: '#F5F4F1', letterSpacing: '-0.04em' }}>
                  Yammer
                </div>
                <div style={{ fontSize: 30, color: MUTED_DARK, marginTop: 10 }}>
                  David Sacks · Microsoft 2012
                </div>
              </div>
            </AbsoluteFill>
          </AbsoluteFill>
        </Sequence>

        <Sequence from={2521} durationInFrames={56}>
          <CinemaPlate
            src={p('company_nyse_trading_floor_1963.jpg')}
            dur={56}
            fromScale={1.04}
            toScale={1.12}
            filter="grayscale(100%) contrast(1.22) brightness(0.38)"
          >
            <GlowingHero text="$1.2B" sub="Microsoft acquires Yammer · 2012" size={160} />
          </CinemaPlate>
        </Sequence>

        {/* S14 — saasflash founder tree (Max Levchin / Roelof Botha / Keith Rabois -> PayPal) */}
        <Sequence from={2577} durationInFrames={205}>
          <NextGenTreeScene />
        </Sequence>

        {/* Silence window #4 */}
        <Sequence from={2782} durationInFrames={20}>
          <AbsoluteFill style={{ backgroundColor: VOID }} />
        </Sequence>

        {/* S15 — Rapid 6-noun hyper-montage (dopemotionzone / metromedia) */}
        <Sequence from={2802} durationInFrames={173}>
          <SixNounMontage />
        </Sequence>

        {/* S16a — usvchq white cursor card */}
        <Sequence from={2975} durationInFrames={67}>
          <WhiteCursorCard words={["it", "didn't", "vanish"]} stagger={6} />
        </Sequence>

        {/* S16b — saasflash 16:9 Frame 10 dark macro phone + glowing amber "viral." */}
        <Sequence from={3042} durationInFrames={38}>
          <CinemaPlate
            src={p('cinema_phone_macro_amber.jpg')}
            dur={38}
            fromScale={1.0}
            toScale={1.08}
            filter="contrast(1.08) brightness(0.62) blur(2px)"
            tint="rgba(0,0,0,0.28)"
          >
            <SpacedWords
              words={[{ text: 'it' }, { text: 'just' }, { text: 'went' }]}
              startFrame={0}
              stagger={3}
              y="38%"
              size={38}
              gap={18}
            />
            <GlowingHero
              text="viral."
              size={152}
              color={AMBER}
              glowColor="rgba(223,112,42,0.62)"
              y="52%"
            />
          </CinemaPlate>
        </Sequence>

        {/* S16c — saasflash 4-point orange sparkle closer */}
        <Sequence from={3080} durationInFrames={52}>
          <SparkleCloser />
        </Sequence>

        {/* Global subtle 35mm analog film grain */}
        <FilmGrain opacity={0.042} />
      </AbsoluteFill>
    </FontLoader>
  );
};
