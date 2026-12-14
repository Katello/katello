import { STATUS } from 'foremanReact/constants';
import { hostInstallableDebsKey } from '../DebsTab/InstallableDebsConstants';
import {
  selectHostInstallableDebs,
  selectHostInstallableDebsStatus,
} from '../DebsTab/InstallableDebsSelectors';
import { hostYumInstallablePackagesKey } from '../PackagesTab/YumInstallablePackagesConstants';
import { selectHostYumInstallablePackages } from '../PackagesTab/YumInstallablePackagesSelectors';

test('installable package caches are scoped by host', () => {
  const state = {
    API: {
      [hostInstallableDebsKey(1)]: {
        response: { results: [{ id: 'deb-a' }] },
        status: STATUS.RESOLVED,
      },
      [hostInstallableDebsKey(2)]: {
        response: { results: [{ id: 'deb-b' }] },
        status: STATUS.PENDING,
      },
      [hostYumInstallablePackagesKey(1)]: {
        response: { results: [{ id: 'pkg-a' }] },
        status: STATUS.RESOLVED,
      },
    },
  };

  expect(selectHostInstallableDebs(state, 1).results[0].id).toBe('deb-a');
  expect(selectHostInstallableDebsStatus(state, 1)).toBe(STATUS.RESOLVED);
  expect(selectHostInstallableDebs(state, 2).results[0].id).toBe('deb-b');
  expect(selectHostInstallableDebs(state, 3)).toEqual({});
  expect(selectHostInstallableDebsStatus(state, 3)).toBe(STATUS.PENDING);
  expect(selectHostYumInstallablePackages(state, 1).results[0].id).toBe('pkg-a');
  expect(selectHostYumInstallablePackages(state, 2)).toEqual({});
});
