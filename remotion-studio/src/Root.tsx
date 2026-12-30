import React from 'react';
import { Composition } from 'remotion';
import { PayPalMafia } from './PayPalMafia';

export const RemotionRoot: React.FC = () => {
  return (
    <Composition
      id="PayPalMafia"
      component={PayPalMafia}
      durationInFrames={3132}
      fps={30}
      width={1920}
      height={1080}
    />
  );
};
