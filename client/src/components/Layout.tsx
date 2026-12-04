import { useCallback, useEffect, useState } from 'react';
import { Outlet, useLocation } from 'react-router-dom';
import Navbar from '@/components/Navbar';
import Sidebar from '@/components/Sidebar';

export default function Layout() {
  const { pathname } = useLocation();
  const [menuOuvert, setMenuOuvert] = useState(false);
  const ouvrirMenu = useCallback(() => setMenuOuvert(true), []);
  const fermerMenu = useCallback(() => setMenuOuvert(false), []);

  useEffect(() => {
    setMenuOuvert(false);
  }, [pathname]);

  return (
    <div className="flex h-full flex-col">
      <Navbar onMenuClick={ouvrirMenu} />
      <div className="flex flex-1 overflow-hidden">
        <Sidebar ouvert={menuOuvert} onFermer={fermerMenu} />
        <main className="min-w-0 flex-1 overflow-auto p-3 sm:p-4 lg:p-6"><Outlet /></main>
      </div>
    </div>
  );
}
