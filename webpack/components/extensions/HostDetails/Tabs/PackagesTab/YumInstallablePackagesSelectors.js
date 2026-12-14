import {
  selectAPIStatus,
  selectAPIError,
  selectAPIResponse,
} from 'foremanReact/redux/API/APISelectors';
import { STATUS } from 'foremanReact/constants';
import { hostYumInstallablePackagesKey } from './YumInstallablePackagesConstants';

export const selectHostYumInstallablePackages = (state, hostId) =>
  selectAPIResponse(state, hostYumInstallablePackagesKey(hostId)) || {};

export const selectHostYumInstallablePackagesStatus = (state, hostId) =>
  selectAPIStatus(state, hostYumInstallablePackagesKey(hostId)) || STATUS.PENDING;

export const selectHostYumInstallablePackagesError = (state, hostId) =>
  selectAPIError(state, hostYumInstallablePackagesKey(hostId));
