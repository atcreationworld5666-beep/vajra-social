import React from 'react';
export const VajraLogo: React.FC<{ size?: number; showTagline?: boolean }> = ({ size = 36, showTagline = false }) => (
  <div className="inline-flex items-center gap-2.5 select-none">
    <svg width={size} height={size} viewBox="0 0 64 64" fill="none" aria-label="VAJRA SOCIAL Logo">
      <defs>
        <linearGradient id="vajraRoyal" x1="6" y1="6" x2="58" y2="58" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#F04F67" /><stop offset="55%" stopColor="#C13B70" /><stop offset="100%" stopColor="#D5AC69" />
        </linearGradient>
      </defs>
      <rect x="4" y="4" width="56" height="56" rx="16" fill="#17131C" stroke="url(#vajraRoyal)" strokeWidth="2.5" />
      <path d="M16 17L29.5 48H34.5L48 17H40L32 36L24 17H16Z" fill="url(#vajraRoyal)" />
      <path d="M34 13L27.5 29H33.5L29.5 43L40.5 25H33.5L34 13Z" fill="#F6F0E8" />
    </svg>
    <div className="leading-none">
      <div className="font-serif font-bold text-lg sm:text-xl tracking-wide bg-gradient-to-r from-[#F6F0E8] via-[#D5AC69] to-[#F04F67] bg-clip-text text-transparent">
        VAJRA SOCIAL
      </div>
      {showTagline && <div className="text-[10px] tracking-[0.18em] uppercase text-[#D5AC69] mt-0.5">Create. Connect. Share. Inspire.</div>}
    </div>
  </div>
);
