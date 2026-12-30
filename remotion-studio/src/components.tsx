import React, { useEffect, useState } from 'react';
import {
  AbsoluteFill,
  continueRender,
  delayRender,
  interpolate,
  spring,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from 'remotion';

export const CREAM = '#F2ECE0';
export const CREAM_SOFT = '#F7F2E7';
export const VOID = '#040406';
export const CHARCOAL = '#121316';
export const INK = '#1B1A1D';
export const AMBER = '#DF702A';
export const AMBER_DEEP = '#B85200';
export const YELLOW_MARKER = '#E9DB3A';
export const WHITE_SOFT = '#F4F3F0';
export const MUTED_DARK = '#9A989E';

export const FONT_SANS = '"InterLocal", "PlusJakartaLocal", -apple-system, sans-serif';
export const FONT_SERIF = '"InstrumentSerifLocal", Georgia, serif';
export const FONT_MONO = '"JetBrainsMonoLocal", monospace';

export const FontLoader: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [handle] = useState(() => delayRender('Loading local Google Fonts'));
  const [ready, setReady] = useState(false);

  useEffect(() => {
    const css = `
      @font-face {
        font-family: 'InterLocal';
        src: url('${staticFile('fonts/Inter-Variable.ttf')}') format('truetype');
        font-weight: 100 900;
        font-style: normal;
        font-display: block;
      }
      @font-face {
        font-family: 'InterLocal';
        src: url('${staticFile('fonts/Inter-Italic-Variable.ttf')}') format('truetype');
        font-weight: 100 900;
        font-style: italic;
        font-display: block;
      }
      @font-face {
        font-family: 'PlusJakartaLocal';
        src: url('${staticFile('fonts/PlusJakartaSans-Variable.ttf')}') format('truetype');
        font-weight: 200 800;
        font-style: normal;
        font-display: block;
      }
      @font-face {
        font-family: 'InstrumentSerifLocal';
        src: url('${staticFile('fonts/InstrumentSerif-Regular.ttf')}') format('truetype');
        font-weight: 400;
        font-style: normal;
        font-display: block;
      }
      @font-face {
        font-family: 'InstrumentSerifLocal';
        src: url('${staticFile('fonts/InstrumentSerif-Italic.ttf')}') format('truetype');
        font-weight: 400;
        font-style: italic;
        font-display: block;
      }
      @font-face {
        font-family: 'JetBrainsMonoLocal';
        src: url('${staticFile('fonts/JetBrainsMono-Variable.ttf')}') format('truetype');
        font-weight: 100 800;
        font-style: normal;
        font-display: block;
      }
    `;
    const style = document.createElement('style');
    style.textContent = css;
    document.head.appendChild(style);
    document.fonts.ready.then(() => {
      setReady(true);
      continueRender(handle);
    });
    return () => {
      style.remove();
    };
  }, [handle]);

  if (!ready) return null;
  return <>{children}</>;
};

export const FilmGrain: React.FC<{ opacity?: number }> = ({ opacity = 0.048 }) => {
  const frame = useCurrentFrame();
  const ox = ((frame * 73) % 256);
  const oy = ((frame * 137) % 256);
  return (
    <AbsoluteFill
      style={{
        pointerEvents: 'none',
        opacity,
        mixBlendMode: 'overlay',
        backgroundImage: `url('${staticFile('photos/film_grain_tile.png')}')`,
        backgroundRepeat: 'repeat',
        backgroundSize: '256px 256px',
        backgroundPosition: `${ox}px ${oy}px`,
      }}
    />
  );
};

export const GoboCreamBg: React.FC<{ warm?: boolean }> = ({ warm = true }) => {
  const frame = useCurrentFrame();
  const drift = interpolate(frame % 240, [0, 240], [-30, 30]);
  return (
    <AbsoluteFill
      style={{
        background: warm
          ? `radial-gradient(ellipse 1400px 950px at 22% 18%, #FAF5EB 0%, ${CREAM} 68%, #E4DBC8 100%)`
          : `radial-gradient(ellipse 1400px 950px at 50% 45%, #F8F6F2 0%, #ECE9E2 70%, #DED9CE 100%)`,
      }}
    >
      {/* Subtle diagonal window-blind gobo light shafts (saasflash signature, soft alpha stops = zero blur cost) */}
      <div
        style={{
          position: 'absolute',
          inset: -260,
          transform: `rotate(-24deg) translateX(${drift}px)`,
          backgroundImage:
            'repeating-linear-gradient(90deg, rgba(27,26,29,0) 0px, rgba(27,26,29,0.030) 28px, rgba(27,26,29,0.032) 80px, rgba(27,26,29,0) 118px, rgba(27,26,29,0) 225px)',
          pointerEvents: 'none',
        }}
      />
    </AbsoluteFill>
  );
};

export const Vignette: React.FC<{ strength?: number }> = ({ strength = 0.48 }) => (
  <AbsoluteFill
    style={{
      pointerEvents: 'none',
      background: `radial-gradient(ellipse 75% 75% at 50% 50%, rgba(0,0,0,0) 45%, rgba(0,0,0,${strength}) 100%)`,
    }}
  />
);

export const SpacedWords: React.FC<{
  words: Array<{ text: string; accent?: boolean; weight?: number; italic?: boolean }>;
  startFrame?: number;
  stagger?: number;
  y?: string | number;
  size?: number;
  color?: string;
  gap?: number;
  glow?: boolean;
  shadow?: boolean;
}> = ({
  words,
  startFrame = 0,
  stagger = 4,
  y = '50%',
  size = 44,
  color = '#F5F4F1',
  gap = 42,
  glow = false,
  shadow = true,
}) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  return (
    <div
      style={{
        position: 'absolute',
        left: 0,
        right: 0,
        top: y,
        transform: 'translateY(-50%)',
        display: 'flex',
        justifyContent: 'center',
        alignItems: 'baseline',
        gap,
        fontFamily: FONT_SANS,
        fontSize: size,
        letterSpacing: '-0.025em',
        padding: '0 100px',
        pointerEvents: 'none',
      }}
    >
      {words.map((w, i) => {
        const local = frame - (startFrame + i * stagger);
        const s = spring({
          frame: Math.max(0, local),
          fps,
          config: { damping: 18, stiffness: 220, mass: 0.7 },
        });
        const opacity = local < 0 ? 0 : interpolate(local, [0, 6], [0, 1], { extrapolateRight: 'clamp' });
        const ty = interpolate(s, [0, 1], [14, 0]);
        const isAmber = Boolean(w.accent);
        return (
          <span
            key={i}
            style={{
              opacity,
              transform: `translateY(${ty}px)`,
              color: isAmber ? AMBER : color,
              fontWeight: w.weight ?? (isAmber ? 600 : 400),
              fontStyle: w.italic ? 'italic' : 'normal',
              textShadow: isAmber && glow
                ? '0 0 36px rgba(223,112,42,0.55), 0 0 12px rgba(223,112,42,0.35)'
                : shadow
                ? '0 2px 18px rgba(0,0,0,0.68)'
                : 'none',
              display: 'inline-block',
            }}
          >
            {w.text}
          </span>
        );
      })}
    </div>
  );
};

export const GlowingHero: React.FC<{
  text: string;
  sub?: string;
  size?: number;
  color?: string;
  glowColor?: string;
  startFrame?: number;
  y?: string;
}> = ({
  text,
  sub,
  size = 136,
  color = '#F8F7F4',
  glowColor = 'rgba(255,255,255,0.42)',
  startFrame = 0,
  y = '50%',
}) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const local = Math.max(0, frame - startFrame);
  const s = spring({ frame: local, fps, config: { damping: 16, stiffness: 180, mass: 0.75 } });
  const scale = interpolate(s, [0, 1], [0.88, 1.0]);
  const opacity = interpolate(local, [0, 5], [0, 1], { extrapolateRight: 'clamp' });
  const blur = interpolate(local, [0, 7], [10, 0], { extrapolateRight: 'clamp' });

  return (
    <div
      style={{
        position: 'absolute',
        left: 0,
        right: 0,
        top: y,
        transform: `translateY(-50%) scale(${scale})`,
        opacity,
        filter: blur > 0.2 ? `blur(${blur}px)` : 'none',
        textAlign: 'center',
        fontFamily: FONT_SANS,
        pointerEvents: 'none',
      }}
    >
      <div
        style={{
          fontSize: size,
          fontWeight: 700,
          letterSpacing: '-0.04em',
          lineHeight: 0.96,
          color,
          textShadow: `0 0 42px ${glowColor}, 0 0 14px ${glowColor}`,
          fontVariantNumeric: 'tabular-nums',
        }}
      >
        {text}
      </div>
      {sub && (
        <div
          style={{
            marginTop: 22,
            fontSize: 28,
            fontWeight: 400,
            letterSpacing: '0.02em',
            color: 'rgba(245,244,240,0.82)',
            textShadow: '0 2px 14px rgba(0,0,0,0.75)',
          }}
        >
          {sub}
        </div>
      )}
    </div>
  );
};

export const BlackIntertitle: React.FC<{
  text: string;
  accentWord?: string;
  size?: number;
  startFrame?: number;
}> = ({ text, accentWord, size = 56, startFrame = 0 }) => {
  const frame = useCurrentFrame();
  const local = Math.max(0, frame - startFrame);
  const opacity = interpolate(local, [0, 6], [0, 1], { extrapolateRight: 'clamp' });
  const scale = interpolate(local, [0, 40], [0.985, 1.015], { extrapolateRight: 'clamp' });
  const parts = accentWord ? text.split(accentWord) : [text];

  return (
    <AbsoluteFill style={{ backgroundColor: VOID, justifyContent: 'center', alignItems: 'center' }}>
      <div
        style={{
          fontFamily: FONT_SANS,
          fontSize: size,
          fontWeight: 400,
          letterSpacing: '-0.03em',
          color: '#F3F2EE',
          opacity,
          transform: `scale(${scale})`,
          padding: '0 120px',
          textAlign: 'center',
        }}
      >
        {accentWord && parts.length === 2 ? (
          <>
            {parts[0]}
            <span
              style={{
                color: AMBER,
                fontWeight: 600,
                textShadow: '0 0 32px rgba(223,112,42,0.48)',
              }}
            >
              {accentWord}
            </span>
            {parts[1]}
          </>
        ) : (
          text
        )}
      </div>
    </AbsoluteFill>
  );
};

export const WhiteCursorCard: React.FC<{
  words: string[];
  startFrame?: number;
  stagger?: number;
}> = ({ words, startFrame = 0, stagger = 5 }) => {
  const frame = useCurrentFrame();
  const visibleCount = Math.min(words.length, Math.max(0, Math.floor((frame - startFrame) / stagger) + 1));
  const cursorBlink = Math.floor(frame / 9) % 2 === 0;
  const scale = interpolate(frame, [0, 90], [0.99, 1.02], { extrapolateRight: 'clamp' });

  return (
    <AbsoluteFill
      style={{
        background: 'radial-gradient(ellipse 75% 75% at 50% 50%, #F7F6F3 0%, #E7E5DF 68%, #CBC8BF 100%)',
        justifyContent: 'center',
        alignItems: 'center',
      }}
    >
      <div
        style={{
          display: 'flex',
          alignItems: 'center',
          gap: 38,
          fontFamily: FONT_SANS,
          fontSize: 48,
          fontWeight: 500,
          letterSpacing: '-0.025em',
          color: INK,
          transform: `scale(${scale})`,
        }}
      >
        {words.slice(0, visibleCount).map((w, i) => (
          <span key={i}>{w}</span>
        ))}
        <span
          style={{
            display: 'inline-block',
            width: 30,
            height: 30,
            backgroundColor: INK,
            opacity: visibleCount >= words.length ? (cursorBlink ? 1 : 0.15) : 1,
            marginLeft: -8,
          }}
        />
      </div>
    </AbsoluteFill>
  );
};

export const MarkerSwipe: React.FC<{
  progress: number;
  color?: string;
  height?: number;
  top?: number;
  skew?: number;
}> = ({ progress, color = AMBER, height = 66, top = -6, skew = -2 }) => {
  const p = Math.max(0, Math.min(1, progress));
  return (
    <span
      style={{
        position: 'absolute',
        left: -10,
        right: -12,
        top,
        height,
        backgroundColor: color,
        transformOrigin: 'left center',
        transform: `scaleX(${p}) skewX(${skew}deg) rotate(-0.6deg)`,
        borderRadius: '6px 10px 4px 8px',
        zIndex: -1,
        opacity: p > 0.01 ? 0.96 : 0,
      }}
    />
  );
};

export const OrangeDiscPortrait: React.FC<{
  src: string;
  name: string;
  sub?: string;
  discSize?: number;
  objectPosition?: string;
  startFrame?: number;
  dark?: boolean;
  discColor?: string;
}> = ({
  src,
  name,
  sub,
  discSize = 300,
  objectPosition = '50% 24%',
  startFrame = 0,
  dark = false,
  discColor = AMBER,
}) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const local = Math.max(0, frame - startFrame);
  const s = spring({ frame: local, fps, config: { damping: 15, stiffness: 200, mass: 0.8 } });
  const discScale = interpolate(s, [0, 1], [0.55, 1]);
  const pOpacity = interpolate(local, [3, 10], [0, 1], { extrapolateRight: 'clamp' });
  const pY = interpolate(s, [0, 1], [28, 0]);

  return (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
      <div style={{ position: 'relative', width: discSize, height: discSize }}>
        <div
          style={{
            position: 'absolute',
            inset: 0,
            borderRadius: '50%',
            backgroundColor: discColor,
            transform: `scale(${discScale})`,
            boxShadow: dark
              ? '0 22px 60px rgba(0,0,0,0.55)'
              : '0 22px 48px rgba(27,26,29,0.16)',
          }}
        />
        <div
          style={{
            position: 'absolute',
            inset: 10,
            borderRadius: '50%',
            overflow: 'hidden',
            opacity: pOpacity,
            transform: `translateY(${pY * 0.25}px)`,
            border: dark ? '3px solid rgba(244,243,240,0.12)' : '3px solid rgba(255,255,255,0.22)',
          }}
        >
          <img
            src={src}
            alt={name}
            style={{
              width: '100%',
              height: '100%',
              objectFit: 'cover',
              objectPosition,
              filter: 'grayscale(100%) contrast(1.12) brightness(1.02)',
            }}
          />
        </div>
      </div>
      <div
        style={{
          marginTop: 22,
          fontFamily: FONT_SANS,
          fontSize: 28,
          fontWeight: 600,
          letterSpacing: '-0.02em',
          color: dark ? '#F4F3F0' : INK,
          opacity: pOpacity,
        }}
      >
        {name}
      </div>
      {sub && (
        <div
          style={{
            marginTop: 4,
            fontFamily: FONT_SANS,
            fontSize: 20,
            fontWeight: 400,
            color: dark ? MUTED_DARK : '#5A554E',
            opacity: pOpacity,
          }}
        >
          {sub}
        </div>
      )}
    </div>
  );
};
